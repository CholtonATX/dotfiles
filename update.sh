#!/usr/bin/env bash
# Moves every flake input to the commit its branch pointed at MIN_AGE_DAYS ago
# (default 14), so nothing lands here before it has been public long enough for
# problems to surface. Use this instead of `nix flake update`, which takes the
# branch head. Review the flake.lock diff, then run ./rebuild.sh.
#
# Ages come from GitHub's record of pushes to each branch, not from commit dates,
# which the commit's author controls. For nixpkgs channel branches this also
# picks a revision the channel actually published, so it is in the binary cache.
# Unauthenticated GitHub API calls are limited to 60 an hour; set GITHUB_TOKEN to
# raise that.
set -euo pipefail
MIN_AGE_DAYS="${MIN_AGE_DAYS:-14}"
cd "$(dirname "${BASH_SOURCE[0]}")"
export NIX_CONFIG="extra-experimental-features = nix-command flakes"

if date -v-1d >/dev/null 2>&1; then
  cutoff=$(date -u -v-"${MIN_AGE_DAYS}"d +%Y-%m-%dT%H:%M:%SZ)   # BSD date (macOS)
else
  cutoff=$(date -u -d "-${MIN_AGE_DAYS} days" +%Y-%m-%dT%H:%M:%SZ)
fi
headers=$(mktemp)
trap 'command rm -f "$headers"' EXIT

gh_api() {
  curl -fsS -D "$headers" ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "$1"
}

# Prints the commit owner/repo's branch pointed at on $cutoff.
rev_at_cutoff() {
  local owner=$1 repo=$2 ref=$3 url page rev oldest_before=""
  # Each request is checked: errexit does not apply inside $(...), and carrying
  # on after a failed request would lock the current head.
  if [[ -z "$ref" ]]; then
    ref=$(gh_api "https://api.github.com/repos/$owner/$repo" | jq -r .default_branch) || return 1
  fi
  url="https://api.github.com/repos/$owner/$repo/activity?ref=refs/heads/$ref&per_page=100"
  while [[ -n "$url" ]]; do
    page=$(gh_api "$url") || return 1
    # Newest first: the first push at or before the cutoff set the head at the cutoff.
    rev=$(jq -r --arg c "$cutoff" 'map(select(.timestamp <= $c)) | .[0].after // empty' <<<"$page")
    if [[ -n "$rev" ]]; then echo "$rev"; return; fi
    oldest_before=$(jq -r '.[-1].before // empty' <<<"$page")
    url=$(grep -i '^link:' "$headers" | sed -n 's/.*<\([^>]*\)>; rel="next".*/\1/p' || true)
  done
  # Every recorded push is newer than the cutoff: the head then was the
  # oldest push's parent, unless the branch did not exist yet.
  if [[ -n "$oldest_before" && "$oldest_before" != 0000000000000000000000000000000000000000 ]]; then
    echo "$oldest_before"
  elif [[ -z "$oldest_before" ]]; then
    # No recorded pushes at all: the current head is older than the cutoff.
    gh_api "https://api.github.com/repos/$owner/$repo/commits/$ref" | jq -r .sha || return 1
  fi
}

overrides=()
# Read inputs from flake.nix, not flake.lock, so a branch change there (such as a
# release bump) is picked up without first locking the new branch's head.
while IFS=$'\t' read -r name owner repo ref; do
  if [[ -z "$owner" ]]; then
    echo "Skipping $name: only github: inputs are supported" >&2
    continue
  fi
  rev=$(rev_at_cutoff "$owner" "$repo" "$ref") || {
    echo "Could not read the push history of $owner/$repo; flake.lock is unchanged" >&2
    exit 1
  }
  if [[ -z "$rev" ]]; then
    echo "$owner/$repo ${ref:-(default branch)} did not exist $MIN_AGE_DAYS days ago" >&2
    exit 1
  fi
  overrides+=(--override-input "$name" "github:$owner/$repo/$rev")
done < <(nix eval --json -f flake.nix inputs --apply 'i: builtins.mapAttrs (n: v: v.url or "") i' |
  jq -r 'to_entries[] | .key as $k | .value
    | capture("^github:(?<owner>[^/]+)/(?<repo>[^/?]+)(/(?<ref>[^?]+))?") // {owner: "", repo: ""}
    | [$k, .owner, .repo, (.ref // "")] | @tsv')

# A plain `nix flake lock` would lock any changed input to its branch head.
if (( ${#overrides[@]} == 0 )); then
  echo "Found no github: inputs in flake.nix; flake.lock is unchanged" >&2
  exit 1
fi
echo "Locking inputs to what their branches held on $cutoff"
nix flake lock "${overrides[@]}"

# dotfiles

Nix config for macOS (nix-darwin + Home Manager + Homebrew) and Linux (standalone Home Manager). Shared user config lives in `home.nix`.

## Prerequisites

Install Nix (official or [Determinate Systems](https://determinate.systems/nix-installer/) installer). `rebuild.sh` enables flakes for its own run. To use flakes elsewhere, add `experimental-features = nix-command flakes` to `~/.config/nix/nix.conf`.

## macOS

> [!WARNING]
> Homebrew runs with `cleanup = "zap"`: every switch **uninstalls any Homebrew package not declared in `configuration.nix`**, including its data. Add packages there before switching.

First run (installs `darwin-rebuild`):

```sh
git clone https://github.com/CholtonATX/dotfiles ~/github/dotfiles
ln -sfn ~/github/dotfiles ~/.dotfiles
sudo nix --extra-experimental-features 'nix-command flakes' run nix-darwin/nix-darwin-26.11#darwin-rebuild -- switch --impure --flake ~/.dotfiles#dotfiles
```

After that, run `./rebuild.sh`. The macOS user is whoever runs it (`$SUDO_USER`, falling back to `$USER`); `--impure` lets the flake read it.

## Linux (Ubuntu)

Works on x86_64 and aarch64; `rebuild.sh` picks `linux-x86_64` or `linux-aarch64` from `uname -m`. Username and home directory come from `$USER` and `$HOME`.

```sh
git clone https://github.com/CholtonATX/dotfiles ~/github/dotfiles
~/github/dotfiles/rebuild.sh
```

Home Manager doesn't change your login shell. To use zsh:

```sh
command -v zsh | sudo tee -a /etc/shells
chsh -s "$(command -v zsh)"
```

## Updating

Edit the config, then run `./rebuild.sh`. It links the repo to `~/.dotfiles`, the path `home.nix` expects, and switches the config for the current OS.

Nothing updates on its own: Nix inputs stay at the revisions in `flake.lock`, and Homebrew neither refreshes nor upgrades during a switch. To take updates, run `./update.sh` (weekly is a good cadence), review the `flake.lock` diff, then run `./rebuild.sh`. `update.sh` locks each input to the commit its branch held 14 days ago (`MIN_AGE_DAYS` changes that), so a bad release has time to be caught before it gets here. Use it instead of `nix flake update`, which takes the newest commits.

Homebrew packages change only when you run `brew upgrade` yourself; Homebrew has no age limit, so anything upgraded is the latest release. Because a switch no longer refreshes Homebrew's package list, run `brew update` before adding a package that is newer than your last refresh. npm installs the newest version that is at least 14 days old (`NPM_CONFIG_MIN_RELEASE_AGE` in `home.nix`). Apps that update themselves, such as browsers and VS Code, are outside all of this.

{
  description = "dotfiles";

  inputs = {
    # Use `github:NixOS/nixpkgs/nixpkgs-26.11` to use Nixpkgs 26.11.
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.11";
    # Use `github:nix-darwin/nix-darwin/nix-darwin-26.11` to use Nixpkgs 26.11.
    nix-darwin.url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";

    home-manager.url = "github:nix-community/home-manager/release-26.11";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";

    # Linux-cached channel for the standalone home-manager output below.
    nixpkgs-linux.url = "github:NixOS/nixpkgs/nixos-26.11";
  };

  outputs = inputs@{ self, nix-darwin, nix-homebrew, home-manager, nixpkgs, nixpkgs-linux }: {
    # Linux: home-manager switch --impure --flake .#linux-$(uname -m)
    # --impure lets the user come from $USER / $HOME instead of being hardcoded.
    homeConfigurations = builtins.listToAttrs (map (arch: {
      name = "linux-${arch}";
      value = home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs-linux {
          system = "${arch}-linux";
          config.allowUnfree = true;
        };
        modules = [
          ./home.nix
          (let
            env = name:
              let value = builtins.getEnv name;
              in if value != "" then value else throw "${name} is empty; run with --impure (see rebuild.sh)";
          in {
            home.username = env "USER";
            home.homeDirectory = env "HOME";
          })
        ];
      };
    }) [ "x86_64" "aarch64" ]);


    # macOS: the installing user comes from $SUDO_USER (darwin-rebuild runs under sudo),
    # falling back to $USER. Needs --impure (see rebuild.sh).
    darwinConfigurations."dotfiles" = let
      sudoUser = builtins.getEnv "SUDO_USER";
      envUser = builtins.getEnv "USER";
      candidate = if sudoUser != "" then sudoUser else envUser;
      username =
        if candidate == "" || candidate == "root"
        then throw "Cannot determine the installing user; run rebuild.sh (sudo + --impure)"
        else candidate;
    in nix-darwin.lib.darwinSystem {
      specialArgs = { inherit username; };
      modules = [
        ./configuration.nix 
        nix-homebrew.darwinModules.nix-homebrew
        home-manager.darwinModules.home-manager
        {
          home-manager.useGlobalPkgs            = true;
          home-manager.useUserPackages          = true;
          # Move pre-existing dotfiles (e.g. a Homebrew-installer ~/.zprofile)
          # aside as <file>.hm-backup instead of aborting activation.
          home-manager.backupFileExtension      = "hm-backup";
          # Replace an existing .hm-backup rather than failing activation.
          home-manager.overwriteBackup          = true;
          home-manager.users.${username} = import ./home.nix;
        }
        ];
    };
  };
}
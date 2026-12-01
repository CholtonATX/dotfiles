{ username, lib, ... }:
let
   homeDir = "/Users/${username}";
   # Same marker nix-darwin's own activation check uses. Needs --impure (see rebuild.sh).
   isDeterminate = builtins.pathExists "/usr/local/bin/determinate-nixd";
in
{
   # Determinate manages its own daemon; on the official installer nix-darwin manages Nix.
   nix.enable = !isDeterminate;
   nix.settings = lib.mkIf (!isDeterminate) {
      experimental-features = [ "nix-command" "flakes" ];
   };

   nixpkgs.config.allowUnfree  = true;
   nixpkgs.hostPlatform       = "aarch64-darwin";

   system.primaryUser = username;

   users.users.${username} = {
      home = homeDir;
   };
   system.stateVersion = 6;
   system.defaults = {
      NSGlobalDomain = {
         AppleInterfaceStyle = "Dark";
         KeyRepeat = 2;                # Fast key repeat
         InitialKeyRepeat = 15;        # Short key repeat
         _HIHideMenuBar = false;        # auto-hide menu bar 
         AppleShowAllExtensions = true;
      };
      dock.autohide = true;
      finder.FXPreferredViewStyle = "Nlsv";        # list view by default 
      finder.CreateDesktop = false;                # clean Create
      trackpad.Clicking = true;                   # tap to click 
   };
   nix-homebrew = {
      enable = true;
      user = username;
      autoMigrate = true;
   };
   homebrew = {
      enable = true;
      onActivation.cleanup = "zap";    # remove anything not listed here
      onActivation.autoUpdate = true;
      onActivation.extraFlags = [ "--force" ];
      taps = [
         "atlassian/acli"
         "crowdstrike/foundry-cli"
      ];
      brews = [
         "atlassian/acli/acli"
         "atuin"
         "crowdstrike/foundry-cli/foundry"
         "bat"
         "eza"
         "fzf"
         "nvm"
         "pyenv"
         "starship"
         "uv"
         "zoxide"
      ];
      casks = [
         "appcleaner"
         "balenaetcher"
         "bbedit"
         "brave-browser"
         "caffeine"
	      "claude-code@latest"
         "cleanshot"
         "font-anka-coder"
         "font-hack-nerd-font"
         "ghostty"
         "google-chrome"
         "grandperspective"
         "hammerspoon"
         "maccy"
         "raycast"
         "rectangle"
         "spotify"
         "visual-studio-code"
         "wezterm"
      ];
   };
   # Weekday 9:00 local CrowdStrike Falcon daily report. Script and prompt live
   # outside this public repo in ~/crowdstrike-daily (reports name employees).
   launchd.user.agents.crowdstrike-daily.serviceConfig = {
      Label = "io.portx.crowdstrike-daily";
      ProgramArguments = [ "/bin/bash" "${homeDir}/crowdstrike-daily/run.sh" ];
      StartCalendarInterval = map (day: { Weekday = day; Hour = 9; Minute = 0; }) [ 1 2 3 4 5 ];
      StandardOutPath = "${homeDir}/crowdstrike-daily/reports/launchd.out.log";
      StandardErrorPath = "${homeDir}/crowdstrike-daily/reports/launchd.err.log";
   };
   security.pam.services.sudo_local.touchIdAuth = true;
}

{
  config,
  lib,
  pkgs,
  ...
}:

let
  imo = pkgs.callPackage ../../pkgs/imo.nix { };
in
{
  nixpkgs.config.allowUnfree = true;

  networking.hostName = "negi";
  networking.localHostName = "negi";
  networking.computerName = "negi";

  system.primaryUser = "hirofumiomi";
  users.users.hirofumiomi = {
    name = "hirofumiomi";
    home = "/Users/hirofumiomi";
    shell = pkgs.zsh;
  };

  programs.zsh.enable = true;
  security.pam.services.sudo_local.touchIdAuth = true;

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [
      "root"
      "hirofumiomi"
    ];
    extra-substituters = [
      "https://cache.numtide.com"
    ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
  };
  nix.gc = {
    automatic = true;
    interval = {
      Weekday = 0;
      Hour = 3;
      Minute = 0;
    };
    options = "--delete-older-than 14d";
  };
  nix.optimise.automatic = true;

  system.keyboard = {
    enableKeyMapping = true;
    remapCapsLockToEscape = true;
  };

  system.defaults = {
    dock = {
      orientation = "right";
      autohide = true;
      show-recents = false;
      mru-spaces = false;
    };
    finder = {
      ShowPathbar = true;
      ShowStatusBar = true;
      FXPreferredViewStyle = "Nlsv";
      AppleShowAllExtensions = true;
    };
    NSGlobalDomain = {
      AppleShowAllExtensions = true;
      KeyRepeat = 2;
      InitialKeyRepeat = 15;
      ApplePressAndHoldEnabled = false;
      "com.apple.trackpad.scaling" = 3.0;
    };
  };

  homebrew = {
    enable = true;
    onActivation.cleanup = "uninstall";
    taps = [
      "k1LoW/tap"
    ];
    brews = [
      "k1LoW/tap/mo"
    ];
    casks = [
      "1password"
      "alt-tab"
      "ankerwork"
      "antigravity"
      "chatgpt"
      "deskpad"
      "font-jetbrains-mono-nerd-font"
      "google-chrome"
      "google-gemini"
      "homerow"
      "linear"
      "notion"
      "raindropio"
      "raycast"
      "tabularis"
      "tailscale-app"
    ];
  };

  system.activationScripts.postActivation.text = lib.mkAfter ''
    "${imo}/bin/ImoCtl" install "${imo}/share/imo/bundle" --user "${config.system.primaryUser}" --select
  '';

  environment.systemPackages = with pkgs; [
    caddy
  ];

  system.stateVersion = 6;
}

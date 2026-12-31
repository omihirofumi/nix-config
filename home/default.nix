{
  config,
  inputs,
  lib,
  pkgs,
  osConfig ? null,
  ...
}:

let
  llmAgents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  kakehashi = pkgs.callPackage ../pkgs/kakehashi.nix { };
  prpr = pkgs.callPackage ../pkgs/prpr.nix { };
in
{
  imports = [
    ./zsh.nix
    ./helix.nix
    ./imo.nix
    ./vcs.nix
    ./files.nix
  ];

  home.stateVersion = "26.11";

  home.sessionPath = [
    "$HOME/.local/bin"
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
    "$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS"
  ];

  home.sessionVariables = {
    FZF_DEFAULT_OPTS = "--layout=reverse";
    NH_FLAKE = "${config.home.homeDirectory}/ghq/hobby/github.com/omihirofumi/nix-config";
    TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE = "/var/run/docker.sock";
  };

  home.packages = with pkgs; [
    age
    llmAgents.antigravity-cli
    bat
    bottom
    llmAgents.claude-code
    llmAgents.codex
    eza
    fd
    gh-dash
    ghq
    jq
    kakehashi
    kubectl
    kubectx
    kubie
    kubernetes-helm
    nh
    nixd
    nixfmt
    prpr
    python3
    ripgrep
    simple-completion-language-server
    sops
    ssh-to-age
    talosctl
    tig
    opentofu
  ];

  programs.rex = {
    enable = pkgs.stdenv.hostPlatform.isLinux;
    sshGuard = false;
  };
  services.rex = {
    enable = pkgs.stdenv.hostPlatform.isLinux;
    tailscale = {
      enable = pkgs.stdenv.hostPlatform.isLinux;
      hostname =
        if osConfig != null && osConfig ? networking.hostName then
          "${osConfig.networking.hostName}-rex"
        else
          "rex";
    };
  };
}

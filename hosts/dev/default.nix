{ pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ./hermes.nix
  ];

  nixpkgs.config.allowUnfree = true;

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [
      "root"
      "@wheel"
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
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  nix.optimise.automatic = true;

  zramSwap.enable = true;
  environment.variables.CARGO_BUILD_JOBS = "8";

  services.qemuGuest.enable = true;
  services.fstrim.enable = true;

  networking.hostName = "dev";
  time.timeZone = "Asia/Tokyo";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.supportedLocales = [
    "en_US.UTF-8/UTF-8"
    "ja_JP.UTF-8/UTF-8"
  ];

  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
    };
  };

  services.tailscale = {
    enable = true;
    useRoutingFeatures = "server";
    extraSetFlags = [ "--advertise-routes=10.200.0.0/24" ];
  };

  networking.interfaces.ens19 = {
    useDHCP = false;
    ipv4.addresses = [
      {
        address = "10.200.0.2";
        prefixLength = 24;
      }
    ];
  };

  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "tailscale0" ];
    interfaces.ens19.allowedTCPPorts = [
      2049
      5000
    ];
  };

  systemd.tmpfiles.rules = [
    "d /srv/k8s-shared 0755 hirofumiomi users -"
    "d /srv/k8s-shared/secrets 0750 hirofumiomi users -"
    "d /srv/k8s-shared/cache 0755 hirofumiomi users -"
  ];

  services.nfs.server = {
    enable = true;
    exports = ''
      /srv/k8s-shared 10.200.0.0/24(rw,sync,no_subtree_check,all_squash,anonuid=1000,anongid=100)
    '';
  };

  services.dockerRegistry = {
    enable = true;
    listenAddress = "0.0.0.0";
    port = 5000;
    enableDelete = true;
    enableGarbageCollect = true;
  };

  virtualisation.docker.enable = true;

  programs.zsh.enable = true;
  programs.nix-ld.enable = true;

  users.users.hirofumiomi = {
    isNormalUser = true;
    linger = true;
    shell = pkgs.zsh;
    extraGroups = [
      "wheel"
      "docker"
      "hermes"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEknsZ4yfcSw8CjYiNikL4PwxOH0tTpM2c9qxTny11u1 GitHub"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIECFKR8X2v9df4Cx/RiSl2YMLxlYeFlLp0hLW2wQJWVR id_ed25519_github"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIFpU/MfPdRhEqAmUKvoMX31i3ANXhVeIU6mG3PpAqH+ omihirofumi@gmail.com"
    ];
  };
  security.sudo.wheelNeedsPassword = false;

  environment.systemPackages = with pkgs; [
    git
    curl
    vim
  ];

  system.stateVersion = "26.11";
}

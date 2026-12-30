{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.hermes-agent;
  hermesVersion =
    (builtins.fromTOML (builtins.readFile "${inputs.hermes-agent}/pyproject.toml")).project.version;
  hermesConfigPath = "${cfg.stateDir}/.hermes/config.yaml";
  mergePublicUrl = pkgs.writeScript "hermes-merge-webapp-public-url" ''
    #!${pkgs.python3.withPackages (ps: [ ps.ruamel-yaml ])}/bin/python3
    import os, shutil, sys, tempfile
    from pathlib import Path
    from ruamel.yaml import YAML

    config_path = Path(sys.argv[1])
    public_url = sys.stdin.read().strip()
    if not public_url:
        sys.exit(0)

    yaml = YAML(typ="safe", pure=True)
    yaml.version = (1, 1)
    yaml.default_flow_style = False
    yaml.sort_base_mapping_type_on_output = False

    existing = {}
    if config_path.exists():
        with open(config_path) as f:
            existing = yaml.load(f) or {}

    webapp = existing.get("webapp")
    if not isinstance(webapp, dict):
        webapp = {}
    webapp["public_url"] = public_url
    existing["webapp"] = webapp

    tmp_fd, tmp_name = tempfile.mkstemp(
        dir=config_path.parent, prefix=config_path.name + ".", suffix=".tmp"
    )
    try:
        with os.fdopen(tmp_fd, "w") as f:
            yaml.dump(existing, f)
            f.flush()
            os.fsync(f.fileno())
        if config_path.exists():
            shutil.copymode(config_path, tmp_name)
        else:
            os.chmod(tmp_name, 0o660)
        os.replace(tmp_name, config_path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise
  '';
in
{
  sops = {
    defaultSopsFile = ../../secrets/dev/hermes.yaml;
    age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
    secrets = {
      "hermes-env" = {
        format = "yaml";
        restartUnits = [ "hermes-agent.service" ];
      };
      "webapp-public-url" = {
        format = "yaml";
        restartUnits = [ "hermes-agent.service" ];
      };
    };
  };

  services.hermes-agent = {
    enable = true;
    package = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
      version = hermesVersion;
    };
    addToSystemPackages = true;
    environmentFiles = [
      config.sops.secrets."hermes-env".path
    ];
    extraPlugins = [
      (pkgs.fetchFromGitHub {
        owner = "francoleff";
        repo = "google-workspace-hermes";
        name = "google-workspace";
        rev = "ae9a3e7847d7f0c02c4fccf2e6c04ed453f2e089";
        hash = "sha256-7iyv4uA8NmreA5+uI7WVUmL4WvcUoKqkPKcXfIrDybw=";
      })
    ];
    environment = {
      API_SERVER_ENABLED = "true";
      API_SERVER_HOST = "127.0.0.1";
      API_SERVER_PORT = "8642";
      LINE_HOST = "127.0.0.1";
      LINE_PORT = "8646";
    };
    settings = {
      command_allowlist = [ "cron_create" ];
      display = {
        personality = "creative";
        platforms.line.tool_progress = "off";
      };
      gateway.platforms.line = {
        enabled = true;
        gateway_restart_notification = false;
      };
      model = {
        provider = "gemini";
        default = "gemini-helium";
        base_url = "https://generativelanguage.googleapis.com/v1beta";
      };
      plugins.enabled = [
        "google"
        "google-workspace"
        "hermes-mobile-app-connector"
      ];
      webapp = {
        enabled = true;
        host = "127.0.0.1";
        port = 9120;
      };
    };
  };

  system.activationScripts."hermes-agent-webapp-public-url" =
    lib.stringAfter [ "hermes-agent-setup" "setupSecrets" ]
      ''
        ${pkgs.util-linux}/bin/setpriv --reuid=${cfg.user} --regid=${cfg.group} --init-groups \
          ${pkgs.coreutils}/bin/env -C / \
          ${mergePublicUrl} ${lib.escapeShellArg hermesConfigPath} \
          < ${lib.escapeShellArg config.sops.secrets."webapp-public-url".path}
      '';
}

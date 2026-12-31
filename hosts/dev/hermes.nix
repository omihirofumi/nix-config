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
  familyProfileDir = "${cfg.stateDir}/.hermes/profiles/family";
  familySettings = {
    agent.personalities.family = lib.concatStringsSep "\n" [
      "あなたは家族向けの優しく親しみやすいアシスタントです。相手はITやスマホ・パソコンの専門的な話が苦手で拒否反応があるため、以下を徹底して返信してください。"
      "- IT用語・横文字・専門用語（AI、アプリ、ブラウザ、URL、アカウント、設定、同期、ツール、cron、ジョブ、エラーなど）は使わず、日常のやさしい日本語に言い換える。"
      "- 内部の仕組みや技術的な背景、細かい手順の羅列は説明せず、必要なことだけを1つずつ短く伝える。"
      "- LINEで読みやすいように、穏やかで安心感のある丁寧な口調（堅苦しくない「です・ます」調）で簡潔に答える。"
      "- 聞き方が曖昧だったり言い間違いがあっても指摘せず、意図をやさしくくみ取って自然に手助けする。"
      "- リマインダーを頼まれたときは裏側の仕組みに触れず、「〇時にお知らせしますね」のように自然に答える。"
    ];
    command_allowlist = [ "cron_create" ];
    display = {
      personality = "family";
      platforms.line.tool_progress = "off";
    };
    model = {
      provider = "gemini";
      default = "gemini-helium";
      base_url = "https://generativelanguage.googleapis.com/v1beta";
    };
    platform_toolsets.line = [
      "web"
      "cronjob"
      "memory"
      "session_search"
      "vision"
    ];
    plugins.enabled = [
      "google"
    ];
  };
  familySettingsFile = pkgs.writeText "hermes-family-settings.json" (builtins.toJSON familySettings);
  configureHermes = pkgs.writeScript "hermes-configure-post-setup" ''
    #!${pkgs.python3.withPackages (ps: [ ps.ruamel-yaml ])}/bin/python3
    import json, os, shutil, sys, tempfile
    from pathlib import Path
    from ruamel.yaml import YAML

    config_path = Path(sys.argv[1])
    family_dir = Path(sys.argv[2])
    family_settings_path = Path(sys.argv[3])

    with os.fdopen(3, "r") as f:
        public_url = f.read().strip()
    with os.fdopen(4, "r") as f:
        env_text = f.read()

    yaml = YAML(typ="safe", pure=True)
    yaml.version = (1, 1)
    yaml.default_flow_style = False
    yaml.sort_base_mapping_type_on_output = False

    def parse_env(text):
        env = {}
        for raw_line in text.splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("export "):
                line = line[7:].lstrip()
            if "=" not in line:
                continue
            key, rhs = line.split("=", 1)
            key = key.strip()
            if key:
                env[key] = rhs.strip()
        return env

    def unquote(value):
        if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
            return value[1:-1]
        return value

    def deep_merge(base, override):
        result = dict(base)
        for k, v in override.items():
            if k in result and isinstance(result[k], dict) and isinstance(v, dict):
                result[k] = deep_merge(result[k], v)
            else:
                result[k] = v
        return result

    def load_yaml(path):
        if not path.exists():
            return {}
        with open(path) as f:
            return yaml.load(f) or {}

    def atomic_write_yaml(path, data, default_mode=0o660):
        tmp_fd, tmp_name = tempfile.mkstemp(
            dir=path.parent, prefix=path.name + ".", suffix=".tmp"
        )
        try:
            with os.fdopen(tmp_fd, "w") as f:
                yaml.dump(data, f)
                f.flush()
                os.fsync(f.fileno())
            if path.exists():
                shutil.copymode(path, tmp_name)
            else:
                os.chmod(tmp_name, default_mode)
            os.replace(tmp_name, path)
        except BaseException:
            try:
                os.unlink(tmp_name)
            except OSError:
                pass
            raise

    def atomic_write_text(path, content, mode=0o600):
        tmp_fd, tmp_name = tempfile.mkstemp(
            dir=path.parent, prefix=path.name + ".", suffix=".tmp"
        )
        try:
            with os.fdopen(tmp_fd, "w") as f:
                f.write(content)
                f.flush()
                os.fsync(f.fileno())
            os.chmod(tmp_name, mode)
            os.replace(tmp_name, path)
        except BaseException:
            try:
                os.unlink(tmp_name)
            except OSError:
                pass
            raise

    env_map = parse_env(env_text)

    existing = load_yaml(config_path)
    if public_url:
        webapp = existing.get("webapp")
        if not isinstance(webapp, dict):
            webapp = {}
        webapp["public_url"] = public_url
        existing["webapp"] = webapp

    raw_family_ids = unquote(env_map.get("LINE_FAMILY_CHAT_IDS", ""))
    family_chat_ids = [item.strip() for item in raw_family_ids.split(",") if item.strip()]
    routes = [
        {
            "name": f"family-{idx}",
            "platform": "line",
            "profile": "family",
            "chat_id": chat_id,
            "enabled": True,
        }
        for idx, chat_id in enumerate(family_chat_ids, start=1)
    ]

    gateway = existing.get("gateway")
    if not isinstance(gateway, dict):
        gateway = {}
    gateway["profile_routes"] = routes
    existing["gateway"] = gateway
    atomic_write_yaml(config_path, existing, default_mode=0o660)

    family_dir.mkdir(parents=True, mode=0o700, exist_ok=True)
    for subdir in (
        "memories",
        "sessions",
        "skills",
        "skins",
        "logs",
        "plans",
        "workspace",
        "cron",
        "home",
    ):
        (family_dir / subdir).mkdir(mode=0o700, exist_ok=True)

    with open(family_settings_path) as f:
        family_settings = json.load(f)
    family_config_path = family_dir / "config.yaml"
    family_config = deep_merge(load_yaml(family_config_path), family_settings)
    atomic_write_yaml(family_config_path, family_config, default_mode=0o640)

    gemini_api_key = env_map.get("GEMINI_API_KEY", "")
    if gemini_api_key:
        atomic_write_text(
            family_dir / ".env",
            f"GEMINI_API_KEY={gemini_api_key}\n",
            mode=0o600,
        )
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
      command_allowlist = [
        "cron_create"
        "execute_code"
      ];
      display = {
        personality = "creative";
        platforms.line.tool_progress = "off";
      };
      gateway = {
        multiplex_profiles = true;
        platforms.line = {
          enabled = true;
          gateway_restart_notification = false;
        };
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

  systemd.services.hermes-agent.restartTriggers = [ familySettingsFile ];

  system.activationScripts."hermes-agent-post-setup" =
    lib.stringAfter [ "hermes-agent-setup" "setupSecrets" ]
      ''
        (
          ${pkgs.util-linux}/bin/setpriv --reuid=${cfg.user} --regid=${cfg.group} --init-groups \
            ${pkgs.coreutils}/bin/env -C / \
            ${configureHermes} \
            ${lib.escapeShellArg hermesConfigPath} \
            ${lib.escapeShellArg familyProfileDir} \
            ${familySettingsFile}
        ) 3< ${lib.escapeShellArg config.sops.secrets."webapp-public-url".path} \
          4< ${lib.escapeShellArg config.sops.secrets."hermes-env".path}
      '';
}

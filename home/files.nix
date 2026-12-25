{
  config,
  lib,
  pkgs,
  ...
}:

let
  repoDir = "${config.home.homeDirectory}/ghq/hobby/github.com/omihirofumi/nix-config";
  liveLink = rel: config.lib.file.mkOutOfStoreSymlink "${repoDir}/${rel}";
  skillNames = [
    "be-ambitious"
    "deep-codebase-research"
    "html-report"
    "output-plan-detailed"
    "repo-walkthrough"
    "study-deck"
  ];
  mkSkillLinks =
    prefix:
    builtins.listToAttrs (
      map (name: {
        name = "${prefix}/${name}";
        value = {
          source = liveLink ".claude/skills/${name}";
        };
      }) skillNames
    );
in
{
  programs.yazi = {
    enable = true;
    settings.mgr.show_hidden = true;
  };

  xdg.configFile = {
    "prpr/config.toml".source = ../.config/prpr/config.toml;
  }
  // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
    "rex".source = liveLink ".config/rex";
  };

  home.file = {
    ".local/bin/agy-claude-rules-hook" = {
      source = ../.local/bin/agy-claude-rules-hook;
      executable = true;
    };
    ".local/bin/clipcopy" = {
      source = ../.local/bin/clipcopy;
      executable = true;
    };
    ".local/bin/journal" = {
      executable = true;
      text = ''
        #!/bin/sh
        set -eu

        file="$HOME/journal/$(date +%Y/%m/%d).md"
        mkdir -p "$(dirname "$file")"

        [ -s "$file" ] && printf '\n' >>"$file"
        printf '# %s\n\n' "$(LC_ALL=C date '+%-I:%M %p')" >>"$file"

        exec hx "$file:$(wc -l <"$file" | tr -d ' ')"
      '';
    };
    ".local/bin/prompt-note" = {
      source = ../.local/bin/prompt-note;
      executable = true;
    };
    ".local/bin/todo" = {
      source = ../.local/bin/todo;
      executable = true;
    };

    ".claude/CLAUDE.md".source = liveLink ".config/agents/AGENTS.md";
    ".codex/AGENTS.md".source = liveLink ".config/agents/AGENTS.md";
    ".gemini/GEMINI.md".source = liveLink ".config/agents/AGENTS.md";
    ".gemini/config/hooks.json".source = liveLink ".config/gemini/hooks.json";
    ".gemini/config/skills".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.agents/skills";
  }
  // mkSkillLinks ".claude/skills"
  // mkSkillLinks ".agents/skills";

  home.activation.ensureFavdirs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.config"
    touch "$HOME/.config/favdirs"
  '';
}

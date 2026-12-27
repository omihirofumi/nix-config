{ ... }:

{
  programs.git = {
    enable = true;
    ignores = [
      ".DS_Store"
      ".diff-ui-interactive-explainer/"
      ".claude-code/"
      ".direnv/"
      ".envrc"
      ".helix"
      "__ignored/"
      "**/.claude/settings.local.json"
    ];
    settings = {
      user = {
        name = "omihirofumi";
        email = "99390907+omihirofumi@users.noreply.github.com";
      };
      merge.conflictStyle = "zdiff3";
      rebase.autoSquash = true;
      ghq.root = "~/ghq/hobby";
      ghq."https://github.com/alpdr/".root = "~/ghq/work";
    };
  };

  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true;
    settings = {
      git_protocol = "https";
      aliases.co = "pr checkout";
    };
  };

  programs.jujutsu = {
    enable = true;
    settings = {
      user = {
        name = "omihirofumi";
        email = "99390907+omihirofumi@users.noreply.github.com";
      };
      ui = {
        merge-editor = ":builtin";
        default-command = "log";
        diff-formatter = ":git";
      };
      "--scope" = [
        {
          "--when".commands = [
            "diff"
            "show"
            "interdiff"
          ];
          ui = {
            diff-formatter = "prpr";
            paginate = "never";
          };
        }
      ];
      merge-tools.prpr = {
        program = "prpr";
        diff-args = [
          "difftool"
          "$left"
          "$right"
        ];
      };
      colors.change_id = "#ff1525";
      aliases = {
        aicommit = [
          "util"
          "exec"
          "--"
          "codex"
          "--dangerously-bypass-approvals-and-sandbox"
          "exec"
          "Review the diff, then commit and use `jj commit -m 'message'`. Follow conventional commits. Do nothing else."
        ];
        dif = [ "diff" ];
        pull = [
          "util"
          "exec"
          "--"
          "sh"
          "-c"
          ''jj git fetch -b "$1" && jj new "$1@origin"''
          "--"
        ];
        tug = [
          "bookmark"
          "advance"
          "--to"
          "@-"
        ];
      };
      remotes.origin.auto-track-created-bookmarks = "*";
      revsets.log = "all()";
    };
  };
}

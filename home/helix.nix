{
  config,
  lib,
  pkgs,
  ...
}:

let
  hxImed = pkgs.callPackage ../pkgs/hx-imed { };
  gitBlameCmd = [
    '':insert-output cd "$(dirname "%{file_path_absolute}")"; tig blame +%{cursor_line} "$(basename "%{file_path_absolute}")" < /dev/tty > /dev/tty 2>&1; printf "\x1b[?1049h\x1b[?2004h" > /dev/tty''
    ":redraw"
  ];
  translateCmd = '':pipe-to python3 -c 'import subprocess, sys, urllib.parse; subprocess.run(["open", "naniapp://translate?source=" + urllib.parse.quote(sys.stdin.read())])' '';
in
{
  programs.helix = {
    enable = true;
    defaultEditor = true;
    package = pkgs.callPackage ../pkgs/hx-ime { };

    settings = {
      theme = "catppuccin_mocha";
      editor = {
        scrolloff = 5;
        line-number = "relative";
        bufferline = "always";
        clipboard-provider = if pkgs.stdenv.hostPlatform.isDarwin then "pasteboard" else "termcode";
        jump-label-alphabet = "fjdkslarueiwoqpvncmxz";
        trim-trailing-whitespace = true;
        color-modes = true;
        statusline = {
          left = [ "mode" ];
          center = [
            "file-name"
            "file-modification-indicator"
          ];
          right = [
            "diagnostics"
            "selections"
            "position"
            "file-indent-style"
            "position-percentage"
            "total-line-numbers"
            "file-type"
          ];
          mode = {
            normal = "NORMAL";
            select = "SELECT";
            insert = "INSERT";
          };
        };
        cursor-shape = {
          normal = "block";
          insert = "bar";
          select = "block";
        };
        soft-wrap.enable = true;
        indent-guides.render = true;
        file-picker = {
          hidden = false;
          git-ignore = false;
        };
        lsp = {
          snippets = false;
          display-progress-messages = true;
        };
      };

      keys = {
        insert = {
          "C-[" = "normal_mode";
          "C-m" = "insert_newline";
          "C-space" = "completion";
          "C-e" = "goto_line_end";
          "C-b" = "move_char_left";
          "C-f" = "move_char_right";
          "C-t" = [ "indent" ];
          "C-d" = [ "unindent" ];
          "C-c" = [ "toggle_comments" ];
          "C-o" = [
            "normal_mode"
            "open_below"
          ];
        };
        normal = {
          "C-y" = [
            ":sh rm -f /tmp/unique-file"
            '':insert-output yazi "%{file_path_absolute}" --chooser-file=/tmp/unique-file''
            '':sh printf "\x1b[?1049h\x1b[?2004h" > /dev/tty''
            ":open %sh{cat /tmp/unique-file}"
            ":redraw"
          ];
          "C-e" = "scroll_down";
          D = "kill_to_line_end";
          x = "extend_line_below";
          X = "extend_line_above";
          tab = "flip_selections";
          y = [
            "yank"
            "yank_to_clipboard"
          ];
          q.q = ":quit!";
          "C-u" = [
            "page_cursor_half_up"
            "align_view_center"
          ];
          "C-k" = [
            "page_cursor_half_up"
            "align_view_center"
          ];
          "C-d" = [
            "page_cursor_half_down"
            "align_view_center"
          ];
          "]"."]" = "goto_next_buffer";
          "["."[" = "goto_previous_buffer";
          space = {
            g = {
              g = "changed_file_picker";
              f = '':sh cd "$(dirname "%{file_path_absolute}")" && gh browse "$(basename "%{file_path_absolute}")"'';
              s = '':sh cd "$(dirname "%{file_path_absolute}")" && gh browse "$(basename "%{file_path_absolute}"):%{selection_line_start}-%{selection_line_end}"'';
              c = '':sh echo "%{buffer_name}:%{selection_line_start}-%{selection_line_end}" | clipcopy'';
              y = '':sh printf "%s" "%{buffer_name}" | clipcopy'';
              b = gitBlameCmd;
            };
            x = translateCmd;
          };
        };
        select = {
          y = [
            "yank"
            "yank_to_clipboard"
          ];
          space = {
            g = {
              g = "changed_file_picker";
              f = '':sh cd "$(dirname "%{file_path_absolute}")" && gh browse "$(basename "%{file_path_absolute}")"'';
              s = '':sh cd "$(dirname "%{file_path_absolute}")" && gh browse "$(basename "%{file_path_absolute}"):%{selection_line_start}-%{selection_line_end}"'';
              c = '':sh echo "%{buffer_name}:%{selection_line_start}-%{selection_line_end}" | clipcopy'';
              y = '':sh printf "%s" "%{buffer_name}" | clipcopy'';
              b = gitBlameCmd;
            };
            x = translateCmd;
          };
        };
      };
    };

    languages = {
      language-server = {
        tsgo = {
          command = "tsc";
          args = [
            "--lsp"
            "--stdio"
          ];
          required-root-patterns = [
            "package.json"
            "tsconfig.json"
            "jsconfig.json"
          ];
        };
        kakehashi = {
          command = "kakehashi";
        };
        nixd = {
          command = "nixd";
        };
        scls = {
          command = "simple-completion-language-server";
          config = {
            feature_words = false;
            feature_snippets = false;
            feature_unicode_input = true;
          };
        };
        lean-prism = {
          command = "lean-prism";
          args = [ "serve" ];
        };
      };

      language = [
        {
          name = "nix";
          language-servers = [ "nixd" ];
          auto-format = true;
          formatter.command = "nixfmt";
        }
        {
          name = "typescript";
          language-servers = [ "tsgo" ];
        }
        {
          name = "tsx";
          language-servers = [ "tsgo" ];
        }
        {
          name = "javascript";
          language-servers = [ "tsgo" ];
        }
        {
          name = "jsx";
          language-servers = [ "tsgo" ];
        }
        {
          name = "html";
          language-servers = [ "vscode-html-languageservice" ];
        }
        {
          name = "markdown";
          language-servers = [ "kakehashi" ];
        }
        {
          name = "json";
          formatter = {
            command = "deno";
            args = [
              "fmt"
              "-"
              "--ext"
              "json"
            ];
          };
        }
        {
          name = "go";
          language-servers = [ "gopls" ];
          auto-format = true;
          formatter.command = "goimports";
        }
        {
          name = "lean";
          language-servers = [
            "lean-prism"
            "scls"
          ];
        }
      ];
    };
  };

  xdg.configFile."helix/themes".source = ../.config/helix/themes;
  xdg.configFile."helix/unicode-input".source = ../.config/helix/unicode-input;

  home.activation = lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
    installHxImed = lib.hm.dag.entryBetween [ "setupLaunchAgents" ] [ "writeBoundary" ] ''
      src="${hxImed}/bin/hx-imed"
      dst="$HOME/.local/libexec/hx-imed"
      state="$HOME/.local/libexec/.hx-imed.src"
      if [ ! -x "$dst" ] || [ ! -f "$state" ] || [ "$(cat "$state")" != "$src" ]; then
        run mkdir -p "$HOME/.local/libexec"
        tmp="$dst.tmp.$$"
        run rm -f "$tmp"
        run cp "$src" "$tmp"
        run chmod 755 "$tmp"
        run /usr/bin/codesign -s - -f --identifier com.omihirofumi.hx-imed "$tmp" >/dev/null
        run mv -f "$tmp" "$dst"
        if [ -z "''${DRY_RUN:-}" ]; then
          printf '%s\n' "$src" >"$state"
        fi
      fi
    '';
  };

  launchd.agents = lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
    hx-imed = {
      enable = true;
      restartTriggers = [ hxImed ];
      config = {
        ProgramArguments = [ "${config.home.homeDirectory}/.local/libexec/hx-imed" ];
        KeepAlive = true;
        RunAtLoad = true;
        ProcessType = "Interactive";
      };
    };
  };
}

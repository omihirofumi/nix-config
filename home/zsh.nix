{ pkgs, ... }:

{
  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;
    config.global.hide_env_diff = true;
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.oh-my-posh = {
    enable = true;
    enableZshIntegration = true;
    settings = builtins.fromJSON (builtins.readFile ../.config/negligible.omp.json);
  };

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion = {
      enable = true;
      highlight = "fg=#808080";
      strategy = [
        "history"
        "completion"
      ];
    };
    syntaxHighlighting.enable = true;
    historySubstringSearch.enable = true;

    history = {
      size = 100000;
      save = 100000;
      extended = true;
      ignoreDups = true;
      ignoreSpace = true;
      share = true;
    };

    # fzf-tab must load after compinit and before autosuggestions/syntax-highlighting wrap ZLE widgets.
    plugins = [
      {
        name = "fzf-tab";
        src = pkgs.zsh-fzf-tab;
        file = "share/fzf-tab/fzf-tab.plugin.zsh";
      }
    ];

    shellAliases = {
      g = "git";
      prompt = "prompt-note";
      cat = "bat";
      ls = "eza -l";
      la = "eza -la";
      ll = "eza -la";
      "agy!" = "agy --dangerously-skip-permissions";
      k = "kubectl";
      kg = "kubectl get";
      kgp = "kubectl get pods";
      kgpa = "kubectl get pods -A";
      kgpw = "kubectl get pods -w";
      kgs = "kubectl get svc";
      kgd = "kubectl get deploy";
      kgn = "kubectl get nodes";
      kga = "kubectl get all";
      kd = "kubectl describe";
      kdp = "kubectl describe pod";
      kl = "kubectl logs";
      klf = "kubectl logs -f";
      ke = "kubectl exec -it";
      kaf = "kubectl apply -f";
      kdel = "kubectl delete";
      kdelf = "kubectl delete -f";
      kctx = "kubectx";
    };

    initContent = ''
      setopt INTERACTIVE_COMMENTS

      if locale -a 2>/dev/null | grep -qiE '^ja_JP\.utf-?8$'; then
        export LANG=ja_JP.UTF-8
        export LC_ALL=ja_JP.UTF-8
      else
        export LANG=C.UTF-8
        export LC_ALL=C.UTF-8
      fi

      bindkey -e
      autoload -Uz edit-command-line
      zle -N edit-command-line
      bindkey '^X^E' edit-command-line
      bindkey '^X^F' fzf-file-widget

      kns() { kubectl config set-context --current --namespace="$1"; }

      if whence -p prpr >/dev/null 2>&1; then
        eval "$(prpr init zsh)"
      fi
      if whence -p jj >/dev/null 2>&1; then
        source <(COMPLETE=zsh jj)
      fi
      if whence -p kubectl >/dev/null 2>&1; then
        source <(kubectl completion zsh)
      fi

      function ghq-dup () {
        local repo src base_dir repo_name
        repo=$(ghq list | grep -v -e '-agent[0-9]' | fzf --reverse --prompt="Dup repo: ")
        [ -z "$repo" ] && return
        src=$(ghq list --full-path --exact "$repo")
        base_dir=$(dirname "$src")
        repo_name=$(basename "$src")
        for suffix in agent1 agent2; do
          local dst="''${base_dir}/''${repo_name}-''${suffix}"
          if [ -d "$dst" ]; then
            echo "already exists: $dst"
          else
            echo "cloning -> $dst"
            git clone "$src" "$dst"
          fi
        done
      }

      function _fzf_src_candidates () {
        local root dir
        local -A repos
        printf '%s\t%s\n' "$HOME/ghq/hobby" hobby
        for root in ''${(f)"$(ghq root --all)"}; do
          for dir in $root/*(-/N) $root/*/*(-/N) $root/*/*/*(-/N); do
            (( ''${+repos[''${dir:h}]} || ''${+repos[''${dir:h:h}]} )) && continue
            [[ -e $dir/.git || -e $dir/.jj ]] || continue
            repos[$dir]=1
            printf '%s\t%s\n' "$dir" "''${dir#$root/}"
          done
        done
      }

      function fzf-src () {
        local selected
        selected=$(_fzf_src_candidates | awk -F '\t' '
          $2 ~ /-agent[0-9]+$/ { printf "%s\t\033[33m[agent] %s\033[0m\n", $1, $2; next }
                               { print }
        ' | fzf --reverse --ansi --delimiter='\t' --with-nth=2 --prompt="repo: ")
        if [ -n "$selected" ]; then
          BUFFER="cd ''${(q)''${selected%%$'\t'*}}"
          zle accept-line
        fi
        zle clear-screen
      }
      zle -N fzf-src
      bindkey '^g' fzf-src

      function fzf-dev () {
        local selected_dir
        selected_dir=$(find "$HOME/Development" -type d -mindepth 1 -maxdepth 3 \
          -not -path "*/.*" \
          -not -path "*/node_modules*" \
          -not -path "*/target*" \
          -not -path "*/build*" | \
          sed "s|$HOME/||" | \
          fzf --reverse --preview "ls -la ~/{}"
        )
        if [ -n "$selected_dir" ]; then
          BUFFER="cd ~/$selected_dir"
          zle accept-line
        fi
        zle clear-screen
      }
      zle -N fzf-dev
      bindkey '^j' fzf-dev

      function pr() {
        if [ "$1" = "-a" ]; then
          (cd "$HOME" && gh dash)
        else
          gh dash "$@"
        fi
      }

      function fzf-favdir () {
        local config_file="$HOME/.config/favdirs"
        if [ ! -f "$config_file" ]; then
          echo "~/.config/favdirs が見つかりません" >&2
          return 1
        fi
        local selected_dir
        selected_dir=$(cat "$config_file" | fzf --reverse --prompt="Favorite dirs > ")
        if [ -n "$selected_dir" ]; then
          BUFFER="cd $selected_dir"
          zle accept-line
        fi
        zle clear-screen
      }
      zle -N fzf-favdir
      bindkey '^]' fzf-favdir

      function Resume {
        fg
        zle push-input
        BUFFER=""
        zle accept-line
      }
      zle -N Resume
      bindkey "^Z" Resume

      function launch-yazi () {
        BUFFER="yazi"
        zle accept-line
      }
      zle -N launch-yazi
      bindkey '^y' launch-yazi

      if [ -f "$HOME/.zshrc_local" ]; then
        source "$HOME/.zshrc_local"
      fi
    '';
  };
}

# Repository Guidelines

## Project structure

This repository manages NixOS (`hosts/dev`, `x86_64-linux`) and macOS via `nix-darwin` (`hosts/negi`, `aarch64-darwin`) from a single Pure Nix Flake (`flake.nix` with `flake-parts`), expected at `~/ghq/hobby/github.com/omihirofumi/nix-config`.

- `hosts/<host>/`: Host-specific system modules (`NixOS` or `nix-darwin`, plus macOS Homebrew casks).
- `home/`: Shared Home Manager configuration (`default.nix`, `zsh.nix`, `helix.nix`, `vcs.nix`, `files.nix`).
- `pkgs/`: Custom derivations (`agy.nix`, `kakehashi.nix`, `prpr.nix`).
- `shells/`: Per-language development shells (`default`, `ts`, `go`, `rust`, `zig`, `lean`).
- `.config/`, `.claude/skills/`, `.local/bin/`: Static assets and helper scripts. Note that `home/files.nix` uses `mkOutOfStoreSymlink` for live-editable files (`.config/agents/AGENTS.md`, `.config/rex`, `.config/gemini/hooks.json`, `.claude/skills/*`) and store copies for the rest.

Keep repository-specific instructions in `AGENTS.md` (imported by `CLAUDE.md`). Edit `.config/agents/AGENTS.md` for global rules shared across all repositories.

## Editing conventions

- Format Nix files with `nix fmt` (`nixfmt`).
- Do not add code or configuration comments unless omitting the comment would cause an inconsistency or destructive behavior.
- Provision CLI tools via Nix rather than Homebrew or `mise`. On `negi`, `homebrew.onActivation.cleanup = "uninstall"` is enabled, so any installed Homebrew formula or cask not listed in `hosts/negi/default.nix` will be uninstalled on switch.
- Nix Flakes only see tracked files inside a Git/`jj` repository; ensure new files are tracked before evaluating or switching.

## Verification and activation

Before switching or committing, evaluate both host derivations to catch cross-platform regressions:

```sh
nix fmt
nix eval --raw .#nixosConfigurations.dev.config.system.build.toplevel.drvPath
nix eval --raw .#darwinConfigurations.negi.config.system.build.toplevel.drvPath
```

Activate changes with `nh darwin switch` on `negi` and `nh os switch` on `dev`.

## Commits and pull requests

Use Jujutsu (`jj --no-pager ...`) to inspect, describe, and push changes. Commit subjects should start with a lowercase action and explain why the change is made (for example, using "since ..."). Report the exact verification commands and outputs when summarizing completed work.

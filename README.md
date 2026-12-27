# nix-config

NixOS (`dev`) と macOS (`negi`) の宣言的構成リポジトリ。標準パスは `~/ghq/hobby/github.com/omihirofumi/nix-config`。

## 設定の反映

```sh
# macOS (negi)
nh darwin switch

# NixOS (dev)
nh os switch
```

適用せずビルドと差分確認だけ行う場合は `switch` を `build` に変える。

## パッケージ・Flake の更新

```sh
# 全入力を更新
nix flake update

# 特定の入力のみ更新
nix flake update nixpkgs
nix flake update rex
nix flake update llm-agents
```

更新後に `nh darwin switch` / `nh os switch` で反映する。独自パッケージ（`pkgs/prpr.nix`・`pkgs/kakehashi.nix`・`pkgs/imo.nix`）はファイル内の `version` とハッシュを更新する。

## 言語別開発シェル (`devShells`)

プロジェクト直下の `.envrc` に以下を書いて `direnv allow` する（`<shell>` は `default` / `ts` / `go` / `rust` / `zig` / `lean`）。

```sh
use flake ~/ghq/hobby/github.com/omihirofumi/nix-config#go
```

一時的に入るだけなら `nix develop ~/ghq/hobby/github.com/omihirofumi/nix-config#go`。

## ロールバックとストア掃除

```sh
# 1つ前の世代へ戻す
sudo darwin-rebuild switch --rollback   # macOS
sudo nixos-rebuild switch --rollback    # NixOS

# 古い世代と不要ストアを即時削除（自動 GC は 14 日周期）
nh clean all --keep-since 7d --keep 3
```

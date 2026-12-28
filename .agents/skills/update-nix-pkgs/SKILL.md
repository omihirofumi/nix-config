---
name: update-nix-pkgs
description: nix-config リポジトリ内のカスタムパッケージ（prpr, imo, kakehashi などの pkgs/*.nix）のバージョンやハッシュ（sha256, hash, cargoHash 等）を更新するときに使う。最新リリースへの追従、指定バージョンへの更新、ハッシュ再計算に対応する。
---

# Nix パッケージのバージョン・ハッシュ更新

## 対象リポジトリとファイル

- リポジトリ: `~/ghq/hobby/github.com/omihirofumi/nix-config`
- 対象: `pkgs/*.nix`（常に最新のファイルを読んで構成を確認する）

主なパッケージの構成例:

| ファイル | パッケージ | 取得方式とハッシュ | 備考 |
| --- | --- | --- | --- |
| `pkgs/prpr.nix` | `prpr` | `fetchFromGitHub` (`hash`: SRI) + `cargoHash` (SRI) | `omihirofumi/prpr` |
| `pkgs/imo.nix` | `imo` | `fetchurl` (`sha256`: base16 hex) | `omihirofumi/imo`, `aarch64-darwin` のみ。`zenzaiModel` は明示指示時のみ更新 |
| `pkgs/kakehashi.nix` | `kakehashi` | `fetchurl` (`sha256`: base16 hex) × 2 | `atusy/kakehashi`, `x86_64-linux` と `aarch64-darwin` の両方を更新 |

## 手順

### 1. 対象とバージョンを確認する

1. 対象の `pkgs/<pkg>.nix` を読み、現在の `version`、URL / リポジトリ、ハッシュ属性名と形式（`sha256` の base16 hex か、`hash` の SRI `sha256-...` か）を確認する。
2. バージョン指定がない場合は GitHub の最新リリースを取得する:
   ```sh
   gh release view --repo <owner>/<repo> --json tagName --jq '.tagName'
   ```
   タグ先頭の `v` を除いた値を新バージョンとする。
3. 既に最新であり、ハッシュ再計算の指示もなければ更新不要と報告して終了する。

### 2. ソースハッシュを取得して更新する

既存ファイルの属性名とハッシュ形式を維持する。

- **`fetchurl` の場合（`imo.nix`, `kakehashi.nix` など）**:
  全プラットフォーム分の URL に対してハッシュを取得する:
  ```sh
  sri=$(nix store prefetch-file --json "<url>" | jq -r '.hash')
  # 既存が base16 hex (sha256 = "...") の場合:
  nix hash convert --hash-algo sha256 --to base16 "$sri"
  ```
  404 になる場合は `gh release view --repo <owner>/<repo> --json assets --jq '.assets[].name'` でアセット名を確認する。

- **`fetchFromGitHub` の場合（`prpr.nix` など）**:
  展開後（NAR）の SRI ハッシュを取得する:
  ```sh
  nix store prefetch-file --unpack --json \
    "https://github.com/<owner>/<repo>/archive/refs/tags/<rev>.tar.gz" \
    | jq -r '.hash'
  ```
  取得した値を `src.hash` に反映する。

### 3. 依存ハッシュ（`cargoHash`, `vendorHash`, `npmDepsHash` 等）を更新する

`rustPlatform.buildRustPackage` など依存ハッシュを持つパッケージは、`version` と `src.hash` を更新した状態でビルドを実行する:

```sh
nix build .#<pkg> --no-link
```

- 依存ハッシュ不一致のエラーが出たら、エラー出力の `got: sha256-...` を該当属性（例: `cargoHash`）に反映し、再度 `nix build .#<pkg> --no-link` が成功することを確認する。
- エラーなくビルドが通れば依存ハッシュの更新は不要。

### 4. フォーマットと検証

`nix-config` リポジトリ直下で以下をすべて実行し、結果を報告する:

```sh
nix fmt -- pkgs/<pkg>.nix
nix build .#<pkg> --no-link
nix eval --raw .#nixosConfigurations.dev.config.system.build.toplevel.drvPath
nix eval --raw .#darwinConfigurations.negi.config.system.build.toplevel.drvPath
jj --no-pager diff
```

- 非対応プラットフォーム限定のパッケージ（例: Linux 上での `imo`）は `nix build` をスキップし、その旨を明記する。

## 注意事項

- `nh darwin switch` / `nh os switch` や `jj commit` は、ユーザーから明示的に依頼された場合のみ実行する。
- `pkgs/imo.nix` の `zenzaiModel` のような外部モデルファイルは、明示的な指示がない限り更新しない。
- 新規ファイルを追加した場合は、`jj` で追跡されている状態にしてから `nix eval` / `nix build` を実行する。

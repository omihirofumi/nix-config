{ pkgs }:

{
  default = pkgs.mkShell {
    packages = with pkgs; [
      nixd
      nixfmt
    ];
  };

  ts = pkgs.mkShell {
    packages = with pkgs; [
      nodejs
      pnpm
      deno
      typescript
      vscode-langservers-extracted
    ];
  };

  go = pkgs.mkShell {
    packages = with pkgs; [
      go
      gopls
      gotools
    ];
  };

  rust = pkgs.mkShell {
    packages = with pkgs; [
      rustc
      cargo
      rustfmt
      clippy
      rust-analyzer
      pkg-config
      openssl
    ];
  };

  zig = pkgs.mkShell {
    packages = with pkgs; [
      zig
      zls
    ];
  };

  lean = pkgs.mkShell {
    packages = with pkgs; [
      elan
    ];
  };
}

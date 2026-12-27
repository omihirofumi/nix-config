{
  lib,
  stdenv,
  helix,
}:

let
  defaultImeHost = if stdenv.hostPlatform.isDarwin then "127.0.0.1" else "negi";
  defaultImePort = 45971;
in
stdenv.mkDerivation {
  pname = "helix";
  inherit (helix) version meta;

  src = ./.;

  buildPhase = ''
    runHook preBuild
    $CC -O2 -Wall -Wextra -pthread \
      -DREAL_HX='"${helix}/bin/hx"' \
      -DDEFAULT_IME_HOST='"${defaultImeHost}"' \
      -DDEFAULT_IME_PORT=${toString defaultImePort} \
      hx-ime.c \
      ${lib.optionalString stdenv.hostPlatform.isLinux "-lutil"} \
      -o hx
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 hx "$out/bin/hx"
    ln -s "${helix}/share" "$out/share"
    runHook postInstall
  '';
}

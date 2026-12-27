{
  lib,
  stdenv,
}:

stdenv.mkDerivation {
  pname = "hx-imed";
  version = "0.1.0";

  src = ./.;

  buildPhase = ''
    runHook preBuild
    $CC -O2 -Wall -Wextra hx-imed.c -framework Carbon -framework CoreFoundation -o hx-imed
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 hx-imed "$out/bin/hx-imed"
    runHook postInstall
  '';

  meta = {
    description = "Switch macOS input source to an ASCII-capable layout on UDP requests from hx-ime";
    platforms = lib.platforms.darwin;
    mainProgram = "hx-imed";
  };
}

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
    $CC -O2 -Wall -Wextra hx-imed.c \
      -framework ApplicationServices \
      -framework Carbon \
      -framework CoreFoundation \
      -o hx-imed
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 hx-imed "$out/bin/hx-imed"
    runHook postInstall
  '';

  meta = {
    description = "Switch macOS input source via hx-ime UDP requests and Ctrl+J/Ctrl+' hotkeys";
    platforms = lib.platforms.darwin;
    mainProgram = "hx-imed";
  };
}

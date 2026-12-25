{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}:

let
  version = "1.0.0";
  sources = {
    x86_64-linux = {
      url = "https://github.com/atusy/kakehashi/releases/download/v${version}/kakehashi-v${version}-x86_64-unknown-linux-gnu.tar.gz";
      sha256 = "47d40b166f3987442a9c624ffa3d50537b7b7b94a23a67cd663857f32da63ed0";
    };
    aarch64-darwin = {
      url = "https://github.com/atusy/kakehashi/releases/download/v${version}/kakehashi-v${version}-aarch64-apple-darwin.tar.gz";
      sha256 = "4421ee3eab5a22b3b67ffe9b42a303e53359b9951fdf319f8c9587c36baf4b17";
    };
  };
  source =
    sources.${stdenv.hostPlatform.system}
      or (throw "Unsupported system for kakehashi: ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation {
  pname = "kakehashi";
  inherit version;

  src = fetchurl source;
  sourceRoot = ".";

  dontStrip = stdenv.hostPlatform.isDarwin;

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    autoPatchelfHook
  ];

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    stdenv.cc.cc.lib
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 kakehashi "$out/bin/kakehashi"
    runHook postInstall
  '';
}

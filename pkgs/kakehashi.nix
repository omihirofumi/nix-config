{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}:

let
  version = "1.1.0";
  sources = {
    x86_64-linux = {
      url = "https://github.com/atusy/kakehashi/releases/download/v${version}/kakehashi-v${version}-x86_64-unknown-linux-gnu.tar.gz";
      sha256 = "6137d017447866ad7e4485c27ff2b46e0966b8fbe9c61bdf9b8208073cf94ad2";
    };
    aarch64-darwin = {
      url = "https://github.com/atusy/kakehashi/releases/download/v${version}/kakehashi-v${version}-aarch64-apple-darwin.tar.gz";
      sha256 = "095acd8aa01178244f53e3860a29f4f33d689bdab5506480a6266d7177d78a93";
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

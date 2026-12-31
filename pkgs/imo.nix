{
  lib,
  stdenvNoCC,
  fetchurl,
}:

let
  zenzaiModel = fetchurl {
    url = "https://huggingface.co/Miwa-Keita/zenz-v3.1-small-gguf/resolve/main/ggml-model-Q5_K_M.gguf";
    sha256 = "4de930c06bef8c263aa1aa40684af206db4ce1b96375b3b8ed0ea508e0b14f6c";
  };
in
stdenvNoCC.mkDerivation rec {
  pname = "imo";
  version = "0.3.2";

  src = fetchurl {
    url = "https://github.com/omihirofumi/imo/releases/download/v${version}/imo-v${version}-aarch64-apple-darwin.tar.gz";
    sha256 = "1cedfd38a974c59d98423fe96b9f75c5e17183bc8f54f4d304cc625010447286";
  };

  sourceRoot = ".";
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/imo/models"
    cp -R Imo.app "$out/share/imo/bundle"
    install -Dm755 bin/ImoCtl "$out/bin/ImoCtl"
    ln -s "${zenzaiModel}" "$out/share/imo/models/zenz-v3.1-small.gguf"
    runHook postInstall
  '';

  passthru = {
    inherit zenzaiModel;
  };

  meta = {
    description = "Post-conversion modeless Japanese IME for macOS";
    homepage = "https://github.com/omihirofumi/imo";
    license = lib.licenses.mit;
    platforms = [ "aarch64-darwin" ];
    mainProgram = "ImoCtl";
  };
}

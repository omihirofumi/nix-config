{
  lib,
  pkgs,
  ...
}:

let
  imo = pkgs.callPackage ../pkgs/imo.nix { };
in
lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
  home.packages = [ imo ];

  home.file."Library/Application Support/Imo/Models/zenz-v3.1-small.gguf" = {
    source = imo.zenzaiModel;
    force = true;
  };
}

{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:

rustPlatform.buildRustPackage rec {
  pname = "prpr";
  version = "0.36.0";

  src = fetchFromGitHub {
    owner = "omihirofumi";
    repo = "prpr";
    rev = "v${version}";
    hash = "sha256-S1cA9WOIUTCVk9GuFn4TdaH9/8MYITP5vWbOAi+qJZ0=";
  };

  cargoHash = "sha256-tL33mXjys/+OL37qcH6x6ML0Cg0oFW8YtfhnThxVcxM=";

  doCheck = false;

  meta = {
    description = "Review GitHub PRs and local Jujutsu diffs with Helix and AI explanations";
    homepage = "https://github.com/omihirofumi/prpr";
    license = lib.licenses.mit;
    mainProgram = "prpr";
  };
}

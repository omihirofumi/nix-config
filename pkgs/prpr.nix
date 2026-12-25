{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:

rustPlatform.buildRustPackage rec {
  pname = "prpr";
  version = "0.35.0";

  src = fetchFromGitHub {
    owner = "omihirofumi";
    repo = "prpr";
    rev = "v${version}";
    hash = "sha256-mCsb+HjfAQSHMfP+IFkcMyd3YA/Dg8Q/E4el9cfu+rM=";
  };

  cargoHash = "sha256-ly67pN+uzXtJ6sDvCo8SQnVb26vOiu+/a9LjqmbcVGg=";

  doCheck = false;

  meta = {
    description = "Review GitHub PRs and local Jujutsu diffs with Helix and AI explanations";
    homepage = "https://github.com/omihirofumi/prpr";
    license = lib.licenses.mit;
    mainProgram = "prpr";
  };
}

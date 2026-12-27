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

  home.activation.installImo = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    uid="$(/usr/bin/id -u)"
    if [ -z "''${DRY_RUN:-}" ]; then
      /bin/launchctl bootout "gui/$uid/org.nix-community.home.hx-imed" 2>/dev/null || true
    fi
    run rm -f "$HOME/.local/libexec/hx-imed" "$HOME/.local/libexec/.hx-imed.src"

    supportDir="$HOME/Library/Application Support/Imo"
    modelsDir="$supportDir/Models"
    modelDst="$modelsDir/zenz-v3.1-small.gguf"
    modelSrc="${imo.zenzaiModel}"
    if [ ! -L "$modelDst" ] || [ "$(/usr/bin/readlink "$modelDst" 2>/dev/null || true)" != "$modelSrc" ]; then
      run mkdir -p "$modelsDir"
      run rm -rf "$modelDst"
      run ln -s "$modelSrc" "$modelDst"
    fi

    destDir="$HOME/Library/Input Methods"
    destApp="$destDir/Imo.app"
    legacyHmApp="$HOME/Applications/Home Manager Apps/Imo.app"
    stateFile="$supportDir/.imo.src"
    targetSrc="${imo}"
    lsregister="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    bundleId="io.github.omihirofumi.inputmethod.Imo"
    defaultCert="Imo Local Code Signing"

    if [ -d "$legacyHmApp" ]; then
      if [ -z "''${DRY_RUN:-}" ]; then
        "$lsregister" -u "$legacyHmApp" 2>/dev/null || true
      fi
      run rm -rf "$legacyHmApp"
    fi

    if [ ! -d "$destApp" ] || [ ! -f "$stateFile" ] || [ "$(cat "$stateFile" 2>/dev/null || true)" != "$targetSrc" ]; then
      # Run in a subshell so the staging cleanup trap does not overwrite Home Manager's traps.
      (
        stageDir="/tmp/imo-hm-staging.$$"
        stageApp="$stageDir/Imo.app"
        trap '"$lsregister" -u "$stageApp" 2>/dev/null || true; rm -rf "$stageDir"' EXIT

        oldSignInfo=""
        oldCdHash=""
        if [ -d "$destApp" ]; then
          oldSignInfo="$(/usr/bin/codesign -dvvv "$destApp" 2>&1 || true)"
          oldCdHash="$(printf '%s\n' "$oldSignInfo" | /usr/bin/awk -F= '/^CDHash=/{print $2; exit}' || true)"
        fi

        if /bin/launchctl asuser "$uid" /usr/bin/security find-identity -v -p codesigning 2>/dev/null | /usr/bin/grep -q "$defaultCert"; then
          signIdentity="$defaultCert"
        else
          signIdentity="-"
        fi

        run mkdir -p "$destDir" "$supportDir"
        if [ -z "''${DRY_RUN:-}" ]; then
          rm -rf "$stageDir"
          mkdir -p "$stageDir"
          /bin/cp -R "$targetSrc/share/imo/bundle" "$stageApp"
          # Nix store files are read-only, so make the staged copy writable before re-signing.
          /bin/chmod -R u+w "$stageApp"

          for framework in "$stageApp/Contents/Frameworks/"*.framework; do
            [ -e "$framework" ] || continue
            /usr/bin/codesign --force --sign "$signIdentity" "$framework"
          done
          /usr/bin/codesign --force --deep --sign "$signIdentity" --identifier "$bundleId" "$stageApp"
          /usr/bin/codesign --verify --deep --strict "$stageApp"

          /usr/bin/pkill -x Imo 2>/dev/null || true
          rm -rf "$destApp"
          /bin/cp -R "$stageApp" "$destApp"
          "$lsregister" -u "$stageApp" 2>/dev/null || true
          "$lsregister" -f "$destApp"

          newSignInfo="$(/usr/bin/codesign -dvvv "$destApp" 2>&1 || true)"
          newCdHash="$(printf '%s\n' "$newSignInfo" | /usr/bin/awk -F= '/^CDHash=/{print $2; exit}' || true)"
          if { printf '%s\n' "$oldSignInfo" | /usr/bin/grep -q "Signature=adhoc" \
               || printf '%s\n' "$newSignInfo" | /usr/bin/grep -q "Signature=adhoc"; } \
             && [ -n "$oldCdHash" ] \
             && [ "$oldCdHash" != "$newCdHash" ]; then
            /bin/launchctl asuser "$uid" /usr/bin/tccutil reset Accessibility "$bundleId"
          fi

          /usr/bin/open -g "$destApp"
          /bin/sleep 0.5
          "$targetSrc/bin/ImoCtl" register "$destApp" --select
          printf '%s\n' "$targetSrc" >"$stateFile"
        fi
      )
    fi

    if [ -z "''${DRY_RUN:-}" ] && [ -d "$destApp" ]; then
      if ! "$targetSrc/bin/ImoCtl" doctor >/dev/null 2>&1; then
        "$targetSrc/bin/ImoCtl" register "$destApp" --select
      fi
    fi
  '';
}

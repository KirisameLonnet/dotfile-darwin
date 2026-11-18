{
  lib,
  stdenvNoCC,
  fetchurl,
  manifest,
}:
# Google Antigravity CLI (agy) is distributed only through Google's rolling
# release manifest (version + URL + SHA-512); there is no npm package, brew
# formula, or nixpkgs derivation. The flake input `agy-release` locks that
# manifest into flake.lock, mirroring how ait-release pins ait-app/ait.
let
  version = manifest.version or (throw "agy: release manifest missing version");
  url = manifest.url or (throw "agy: release manifest missing url");
  sha512 = manifest.sha512 or (throw "agy: release manifest missing sha512");
in
assert lib.assertMsg (builtins.match "https://storage\\.googleapis\\.com/antigravity-public/antigravity-cli/.+/cli_mac_arm64\\.tar\\.gz" url != null)
  "agy: unexpected upstream asset URL";
assert lib.assertMsg (builtins.match "[0-9a-f]{128}" sha512 != null)
  "agy: missing or invalid SHA-512";
stdenvNoCC.mkDerivation {
  pname = "agy";
  inherit version;

  src = fetchurl {
    inherit url;
    # fetchurl takes a raw hex SHA-512, which is exactly what the manifest
    # publishes.
    inherit sha512;
  };

  # The tarball contains a single `antigravity` binary at its root.
  sourceRoot = ".";
  dontBuild = true;
  # Preserve the upstream binary and its code signature verbatim.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -m 0555 -D antigravity "$out/bin/agy"
    /usr/bin/codesign --verify --strict "$out/bin/agy"
    runHook postInstall
  '';

  meta = {
    description = "Google Antigravity CLI (agy)";
    homepage = "https://antigravity.google/docs/cli/";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "agy";
  };
}

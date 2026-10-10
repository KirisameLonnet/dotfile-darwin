{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
  release,
}:
let
  candidates = builtins.filter
    (asset: builtins.match "Ait(-[^/\\\\]+)?-macos-arm64\\.zip" asset.name != null)
    release.assets;
  asset =
    if release.draft || release.tag_name != "nightly" then
      throw "Ait: expected the published nightly release"
    else if builtins.length candidates != 1 then
      throw "Ait: expected exactly one macOS arm64 ZIP"
    else
      builtins.head candidates;
  url = "https://github.com/ait-app/ait/releases/download/nightly/${asset.name}";
  digest = asset.digest or "";
in
assert lib.assertMsg (asset.browser_download_url == url) "Ait: unexpected upstream asset URL";
assert lib.assertMsg (builtins.match "sha256:[0-9a-f]{64}" digest != null)
  "Ait: missing or invalid GitHub asset SHA-256";
stdenvNoCC.mkDerivation {
  pname = "ait";
  # Build identity only: app versions may repeat, decrease, or change format.
  version = "nightly-${toString asset.id}";

  src = fetchurl {
    inherit url;
    sha256 = lib.removePrefix "sha256:" digest;
  };

  nativeBuildInputs = [ unzip ];
  sourceRoot = ".";
  dontBuild = true;
  # Preserve the upstream bundle and its code signature verbatim.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    cp -R Ait.app "$out/Applications/"
    /usr/bin/codesign --verify --deep --strict "$out/Applications/Ait.app"
    runHook postInstall
  '';

  meta = {
    description = "Ait desktop nightly";
    homepage = "https://github.com/ait-app/ait";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}

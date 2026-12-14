{ lib, stdenvNoCC, fetchurl, release }:
# ashpipe: 使用上游 GitHub release 的预编译 darwin-arm64 二进制，
# 版本/URL/SHA-256 来自 flake input `ashpipe-release`，避免本地编译 Go 工程。
let
  asset = lib.findSingle (a: a.name == "ashpipe_darwin_arm64.tar.gz")
    (throw "ashpipe: darwin-arm64 asset not found")
    (throw "ashpipe: multiple darwin-arm64 assets")
    release.assets;
  url = "https://github.com/KirisameLonnet/ashpipe/releases/download/${release.tag_name}/${asset.name}";
  digest = asset.digest or "";
in
assert lib.assertMsg (!release.draft && !release.prerelease) "ashpipe: expected a stable release";
assert lib.assertMsg (asset.browser_download_url == url) "ashpipe: unexpected upstream asset URL";
assert lib.assertMsg (builtins.match "sha256:[0-9a-f]{64}" digest != null)
  "ashpipe: missing or invalid GitHub asset SHA-256";
stdenvNoCC.mkDerivation {
  pname = "ashpipe";
  version = lib.removePrefix "v" release.tag_name;

  src = fetchurl {
    inherit url;
    sha256 = lib.removePrefix "sha256:" digest;
  };

  sourceRoot = ".";
  dontBuild = true;
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -m 0555 -D ashpipe $out/bin/ashpipe
    runHook postInstall
  '';

  meta = {
    description = "ashpipe: SSH native agent bridge (upstream prebuilt binary)";
    homepage = "https://github.com/KirisameLonnet/ashpipe";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "ashpipe";
  };
}

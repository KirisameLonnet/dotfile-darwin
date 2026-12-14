{ lib, stdenvNoCC, fetchurl, release }:
# Oh My Pi (omp): 直接使用上游发布的预编译 darwin-arm64 二进制，
# 避免本地从源码编译 Rust 工程。版本/URL/SHA-256 来自 flake input
# `omp-release`（GitHub latest release 元数据），`nix flake update omp-release`
# 即可升级，无需手改 hash。
let
  asset =
    if release.draft || release.prerelease then
      throw "omp: expected a published stable release"
    else
      lib.findSingle (a: a.name == "omp-darwin-arm64")
        (throw "omp: darwin-arm64 asset not found")
        (throw "omp: multiple darwin-arm64 assets")
        release.assets;
  url = "https://github.com/can1357/oh-my-pi/releases/download/${release.tag_name}/${asset.name}";
  digest = asset.digest or "";
in
assert lib.assertMsg (asset.browser_download_url == url) "omp: unexpected upstream asset URL";
assert lib.assertMsg (builtins.match "sha256:[0-9a-f]{64}" digest != null)
  "omp: missing or invalid GitHub asset SHA-256";
stdenvNoCC.mkDerivation {
  pname = "omp";
  version = lib.removePrefix "v" release.tag_name;

  src = fetchurl {
    inherit url;
    sha256 = lib.removePrefix "sha256:" digest;
  };

  dontUnpack = true;
  dontBuild = true;
  # 保留上游二进制原样，不做 strip/patch。
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -m 0555 -D $src $out/bin/omp
    runHook postInstall
  '';

  meta = {
    description = "Oh My Pi AI coding agent (upstream prebuilt binary)";
    homepage = "https://omp.sh";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "omp";
  };
}

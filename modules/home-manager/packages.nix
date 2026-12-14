# Unified Package Management
{ config, pkgs, lib, inputs, system, ... }:

{
  # Import all package modules
  imports = [
    ./packages/ai.nix          # AI/ML tools (includes Node.js)
    ./packages/development.nix # Development tools
    ./packages/media.nix       # Media processing tools
    ./packages/network.nix     # Network tools
    ./packages/system.nix      # System utilities
    ./packages/terminal.nix    # Terminal and CLI tools
    ];

  # Core packages that don't fit into specific categories
  home.packages = with pkgs; [
    # Essential utilities
    unzip              # ZIP extractor
    p7zip              # 7-Zip archiver
    (pkgs.callPackage ../../packages/ashpipe.nix {
      release = builtins.fromJSON (builtins.readFile inputs.ashpipe-release.outPath);
    }) # ashpipe: 上游预编译二进制，避免本地编译
  ];
}

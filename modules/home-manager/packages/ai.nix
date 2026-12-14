# AI/ML Tools Package Configuration
{ config, pkgs, inputs, ... }:

{
  home.packages = with pkgs; [
    # Node.js (required for Gemini CLI & Copilot Agent)
    nodejs_22              # Node.js v22 LTS
    github-copilot-cli     # Copilot Agent for @workspace support
    claude-code            # Anthropic Claude Code CLI
    opencode               # OpenCode AI coding agent
    (pkgs.callPackage ../../../packages/omp.nix {
      release = builtins.fromJSON (builtins.readFile inputs.omp-release.outPath);
    }) # Oh My Pi: 上游预编译二进制，避免本地编译
    (pkgs.callPackage ../../../packages/agy.nix {
      manifest = builtins.fromJSON (builtins.readFile inputs.agy-release.outPath);
    }) # Google Antigravity CLI (agy), 自建打包: 上游仅滚动 manifest 分发
    
    # Python AI/ML ecosystem
    python3
    python3Packages.pip
    python3Packages.virtualenv
    python313Packages.uv
  ];
}

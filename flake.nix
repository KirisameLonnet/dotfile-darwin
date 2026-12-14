{
  description = "Modern modular macOS configuration with nix-darwin + home-manager + yabai";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ashpipe-release = {
      url = "file+https://api.github.com/repos/KirisameLonnet/ashpipe/releases/latest";
      flake = false;
    };
    # Lock release metadata, so updating only this input discovers the current
    # stable asset and its checksum without parsing the application's version.
    ait-release = {
      url = "file+https://api.github.com/repos/ait-app/ait/releases/latest";
      flake = false;
    };
    # Same pattern as ait-release, but for Google Antigravity CLI (agy):
    # the rolling manifest pins version, download URL and SHA-512.
    agy-release = {
      url = "file+https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/darwin_arm64.json";
      flake = false;
    };
    # Same pattern for Oh My Pi (omp): prebuilt binary, no local Rust build.
    omp-release = {
      url = "file+https://api.github.com/repos/can1357/oh-my-pi/releases/latest";
      flake = false;
    };
  };

  # 声明 inputs，将它们接到 darwinSystem 和可单独安装的软件包上。
  # 具体配置与包级别改写（overlay）的实现放在 modules/ 里；
  # 这里将 overlay 接到唯一一次 nixpkgs 实例化上，理由见 README §4.11–12。
  outputs =
    inputs@{
      self,
      nixpkgs,
      nix-darwin,
      home-manager,
      ...
    }:
    let
      system = "aarch64-darwin";
      hostName = "Lonnets-MacBook-Air";

      # 全仓库只实例化一次 nixpkgs，靠下面的 `nixpkgs.pkgs` 交给 darwinSystem，
      # home-manager 再通过 useGlobalPkgs 复用同一份。
      # （原来是这里 import 一次、模块里再用 nixpkgs.config/overlays 触发第二次，
      #  等于把整个 nixpkgs 求值两遍。）
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = [
          (import ./modules/darwin/documentation-overlay.nix {
            nixpkgsSource = nixpkgs.outPath;
            nixpkgsRevision = nixpkgs.rev;
          })
        ];
      };
    in
    {
      packages.${system} = {
        ait = pkgs.callPackage ./packages/ait.nix {
          release = builtins.fromJSON (builtins.readFile inputs.ait-release.outPath);
        };
        omp = pkgs.callPackage ./packages/omp.nix {
          release = builtins.fromJSON (builtins.readFile inputs.omp-release.outPath);
        };
        agy = pkgs.callPackage ./packages/agy.nix {
          manifest = builtins.fromJSON (builtins.readFile inputs.agy-release.outPath);
        };
      };

      darwinConfigurations.${hostName} = nix-darwin.lib.darwinSystem {
        modules = [
          # 系统层
          ./modules/darwin

          # 用户层，作为 nix-darwin 模块集成
          home-manager.darwinModules.home-manager
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = "backup";
              extraSpecialArgs = { inherit inputs system; };
              users.lonnetkirisame = import ./modules/home-manager;
            };
          }

          # 只有真正属于 flake 层的东西放这里
          {
            nixpkgs.pkgs = pkgs;
            system.configurationRevision = self.rev or self.dirtyRev or null;
          }
        ];
      };

      checks.${system}.darwin = self.darwinConfigurations.${hostName}.system;
      formatter.${system} = pkgs.nixfmt-tree;

      # Development shell for working on the configuration
      devShells.${system}.default = pkgs.mkShell {
        buildInputs = with pkgs; [
          nil # Nix language server
          nixfmt-tree # Nix tree formatter
          nix-tree # Explore nix dependencies
        ];
      };
    };
}

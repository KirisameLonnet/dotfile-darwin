# nixconfig

这台 Mac 的唯一事实来源（single source of truth）。基于 [nix-darwin](https://github.com/nix-darwin/nix-darwin) + [home-manager](https://github.com/nix-community/home-manager) 的声明式 macOS 配置：系统偏好、软件包、窗口管理（yabai + skhd）、终端与编辑器，全部由本仓库定义。

> 目标机器：`Lonnets-MacBook-Air` · `aarch64-darwin` · 用户 `lonnetkirisame` · [Determinate Nix](https://determinate.systems/)

本文档按使用频率编排：日常操作在最前，架构与决策记录居中，装机流程与速查表在后。

---

## 1. 日常操作

99% 的情况下你只需要这一条（在仓库根目录）：

```bash
sudo darwin-rebuild switch --flake .
```

更新依赖时，先审查锁文件、再验证、最后切换：

```bash
nix flake update            # 或只更新一个：nix flake update nixpkgs
git diff -- flake.lock
sudo darwin-rebuild check --flake .
sudo darwin-rebuild switch --flake .
```

Ait 由 `packages/ait.nix` 打包为 `.#ait`，上游是 [ait-app/ait 最新正式版](https://github.com/ait-app/ait/releases/latest)。`ait-release` 输入将发布元数据锁入 `flake.lock`，按平台选择 ZIP，并用 GitHub 资产 SHA-256 校验下载；构建时保留并验证应用代码签名。只使用资产 ID 和摘要识别构建，不解析或比较应用版本号。2026-11-06 因上游 `nightly` release 已不可用（HTTP 404），改用 `/releases/latest`，并移除旧 `ait-nightly` 输入；已实际更新锁文件、构建 `v0.1.29` 并通过 `codesign --verify --deep --strict`，应用签名 Team ID 为 `SVS7GV79T9`。

Ait 安装到默认用户 Nix profile（`~/.nix-profile`），`modules/home-manager/ait.nix` 只管理 `~/Applications/Ait.app` 到该 profile 的链接。以下命令在仓库根目录执行。首次安装：

```bash
nix flake update ait-release
nix profile add .#ait
```

之后**只更新 Ait**（退出应用后执行，完成后重新打开）：

```bash
nix flake update ait-release
nix profile upgrade ait
```

这两条命令只更新 `ait-release` 输入和默认 profile 中的 Ait，不执行整机 activation，也不触发 Homebrew/npm 更新。必须先更新锁文件，再升级 profile；单独执行 `nix profile upgrade ait` 仍使用当前锁定的发布。回滚使用 `nix profile rollback`，会回滚默认 profile 的整个上一代（包括其中其他软件包的变更）。2026-10-10 已将 Ait 从独立 profile 迁入默认 profile，并切换应用链接。原有 Python 更新器和每日 launchd 更新任务已移除。

若升级后应用能打开，但 Launchpad 搜不到，重新登记应用并刷新 Dock 即可；不需要重装或重置 Launchpad 布局：

```bash
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$HOME/Applications/Ait.app"
killall Dock
```

直接打开应用：`open ~/Applications/Ait.app`。2026-10-29 已实际验证上述登记和刷新后，Launchpad 搜索 `ait` 恢复显示。

### agy（Google Antigravity CLI）

`agy` 由 `packages/agy.nix` 打包，经 `packages/ai.nix` 装进 home-manager（`darwin-rebuild switch` 后 per-user profile 即有 `bin/agy`）。上游只通过[滚动 manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/darwin_arm64.json) 分发（版本 + 下载 URL + SHA-512），没有 npm 包、Homebrew formula，也不在 nixpkgs（brew 的 `antigravity` cask 只含 Antigravity.app，不带 CLI），因此必须自建打包。`agy-release` 输入把 manifest 锁进 `flake.lock`（与 `ait-release` 同一模式）；fetchurl 直接用 manifest 的 hex SHA-512 校验，`dontFixup` 保留二进制原样及其代码签名（构建时 `codesign --verify` 验证）。

CLI 默认会在后台自更新，这在只读 Nix store 里必然失败。`shell.nix` 的 `AGY_CLI_DISABLE_AUTO_UPDATE="true"`（写入 `.zshenv`/`.zprofile`，官方文档的开关）禁用之；更新走 `nix flake update agy-release && sudo darwin-rebuild switch --flake .`。2026-11-18 已实际构建 `1.5.10` 并验证 `--version`、签名。

其余命令（build / fmt / develop 等）见[附录 A](#附录-a命令速查)。

## 2. 改什么，去哪儿改

| 想改的东西 | 编辑这里 | 生效方式 |
| :--- | :--- | :--- |
| CLI 工具 / 软件包 | `modules/home-manager/packages/{ai,development,media,network,system,terminal}.nix` | rebuild |
| GUI 应用、cask 字体、App Store 应用 | `modules/darwin/homebrew.nix`（`casks` / `masApps`） | rebuild |
| 默认打开方式（媒体文件→VLC） | `modules/home-manager/default-apps.nix` | rebuild |
| 网络工具、VPN（ZeroTier 等） | `modules/darwin/network.nix` + `modules/home-manager/packages/network.nix` | rebuild |
| 快捷键 | `config/skhd/skhdrc` | **rebuild**（见下方说明） |
| 窗口规则 / 布局 / 动画 | `config/yabai/yabairc` | **rebuild**（见下方说明） |
| Shell 别名、环境变量 | `modules/home-manager/shell.nix` | rebuild |
| 临时环境变量（免 rebuild） | `~/.custom-env/*.env` | 新开 shell 即生效 |
| Neovim 插件 / LSP / 快捷键（`Space a o` 切换右侧 OMP 终端） | `modules/home-manager/editor/nvim.nix` | rebuild 后重启 Neovim |
| kitty 外观与行为 | `modules/home-manager/terminal.nix` | rebuild |
| git 身份、tmux、fzf | `modules/home-manager/development.nix` | rebuild |
| npm 全局 CLI | `development.nix` 顶部的 `npmGlobalPackages` | rebuild |
| Docker VM 规格（CPU/内存/磁盘） | `colima start --edit` | **不用 rebuild**（见 §4.13） |
| Docker 相关 CLI / 自启 agent | `packages/development.nix` 的 CONTAINERS 段 / `home-manager/development.nix` | rebuild |
| macOS 系统偏好（Dock、键盘、手势…） | `modules/darwin/system.nix` | rebuild |
| Nix 管理的字体 | `modules/darwin/fonts.nix` | rebuild |
| 自定义打包 | `packages/`（现有示例：`wwan-manager.nix`） | rebuild |

> **为什么改 yabairc/skhdrc 也要 rebuild**：这两个文件在构建时被 `builtins.readFile` 嵌入 launchd 服务定义，并非运行时读取。`wm-reload` 只重启服务，不会加载未 rebuild 的改动。

Neovim 的 `~/.config/nvim/lua/config/keymaps.lua` 由 Nix 生成并链接到只读的 `/nix/store`；不要直接编辑或强制写入。快捷键应修改 `modules/home-manager/editor/nvim.nix` 中对应的 `.text` 区块，再 rebuild。

## 3. 心智模型

### 3.1 一个 flake，两层管理

```
flake.nix
└── darwinConfigurations."Lonnets-MacBook-Air"
    ├── modules/darwin/           系统层（root 权限域）
    │   ├── system.nix              macOS defaults、键盘/触控板、launchd、Touch ID sudo
    │   ├── fonts.nix               Nerd Fonts 等（Nix 管理）
    │   ├── homebrew.nix            Homebrew 声明式管理（brews + casks）
    │   ├── network.nix             网络栈：ZeroTier 等 VPN / 网络类 brew 与 cask
    │   └── window-manager.nix      yabai + skhd 服务
    └── modules/home-manager/     用户层（$HOME 权限域，作为 nix-darwin 模块集成）
        ├── packages/               按类别拆分的软件包清单
        ├── shell.nix               zsh + starship
        ├── terminal.nix            kitty
        ├── development.nix         git、tmux、fzf、npm 全局包
        ├── editor/nvim.nix         Neovim（LazyVim）
        ├── ui.nix                  yabai/skhd 配置链接、wm-status / wm-reload 脚本
        ├── envdir.nix              direnv + nix-direnv
        ├── default-apps.nix        duti 绑定默认打开方式（媒体 → VLC）
        └── fastfetch.nix           fastfetch
```

划分原则：需要 root / 作用于整机的进系统层，只影响 `$HOME` 的进用户层。

### 3.2 配置的三种形态

1. **Nix module options** —— 大多数配置（`programs.kitty`、`system.defaults`…），改动即声明。
2. **原生配置文件**（`config/` 目录）—— yabai、skhd、fastfetch 保留原生格式，构建时由 Nix 引入。窗口管理行为的**单一事实来源是 `yabairc` / `skhdrc`**，`window-manager.nix` 只负责装包和管理服务，两边不重复定义（避免配置冲突，且保留工具的完整功能面）。
3. **运行时逃生舱** —— 少数刻意留在声明式体系之外的东西：
   - `~/.custom-env/*.env`：zsh 启动时自动 source，放密钥和机器本地变量，改动免 rebuild；
   - `ASHPIPE_ENABLE_ZSH_HOOK=1`：按需启用 ashpipe 的 zsh hook（默认关闭，因为它在 `cd` 时探测远程门户，不可达时会阻塞）。
   - **colima 的 `~/.colima/default/colima.yaml`**：VM 规格（CPU/内存/磁盘）的事实来源，`colima start --edit` 改，免 rebuild，见 §4.13。

### 3.3 软件包的四个来源

| 来源 | 用于 | 例子 |
| :--- | :--- | :--- |
| **Nix**（默认） | 一切 CLI 与开发工具 | eza、ripgrep、rustc、go、claude-code |
| **Homebrew cask** | GUI .app（需要稳定路径给 macOS 权限系统，**或需要可写的 app bundle**）、Apple 字体、内核扩展 | vesktop、vscode、macfuse、font-sf-pro、flutter、libreoffice |
| **Homebrew brew** | macOS 专属或 Nix 中缺失的 CLI | switchaudio-osx、nowplaying-cli |
| **npm 全局**（activation 脚本） | 迭代太快、不值得等 nixpkgs 的 CLI | wrangler、@openai/codex@latest |

PATH 顺序保证 **Nix 优先于 Homebrew**；新装包默认走 Nix，除非命中后三类的理由。

## 4. 设计决策记录

未来的自己：下面这些"看起来很怪"的地方都是故意的，改之前先读原因。

1. **`nix.enable = false`**（`system.nix`）—— Determinate Nix 自己管理 daemon 和 `/etc/nix/nix.conf`，这是 nix-darwin 官方的兼容方式。全局 Nix 设置去 `/etc/nix/nix.custom.conf` 改，不要试图让 nix-darwin 接管。
2. **自制 Rust 工具链**（`packages/development.nix` 的 `rustToolchain`）—— 把 rustc/cargo/rustfmt 组装成一个自带 sysroot 的目录，并将 std 源码嫁接进 `lib/rustlib/src/`，让 rust-analyzer 能跳转标准库定义。不要换成裸的 `rustc` + `cargo` 组合，会破坏 rust-analyzer。
3. **Neovim 禁用 Mason**（`editor/nvim.nix`）—— LSP / formatter 全部由 Nix 提供（nil、vtsls、pyright、ruff、rust-analyzer…），Mason 的 `ensure_installed` 清空。Mason 下载的二进制在 Nix 环境下不可靠，且会产生双头管理。
4. **kitty 关闭配置热重载**（`auto_reload_config = -1`）—— 配置监视器会顺着 home-manager 符号链接进入 `/nix/store/.links/`，打开 6 万+ 文件描述符。
5. **maxfiles 提到 524288**（两个 launchd daemon）—— 默认 122880 在 Nix 重度场景（kitty + zsh + store watcher）下会耗尽。
6. **zsh 里显式规整 PATH** —— 把 `~/.nix-profile/bin` 移出、把 `/etc/profiles/per-user/...` 提前，优先使用 nix-darwin 管理的软件包。2026-10-10 已清理旧 standalone Home Manager profile 及其链接；`~/.nix-profile` 恢复指向 `~/.local/state/nix/profiles/profile`，供不带 `--profile` 的 `nix profile` 命令使用。Ait 已安装到该默认 profile，应用通过 `~/Applications/Ait.app` 打开。
7. **vesktop 用 cask 而不是 Nix** —— macOS 的权限（TCC）绑定应用路径，Nix store 路径每次更新都变，会反复丢权限。
8. **Homebrew 强制 `require_sha` + 关闭遥测**；`autoUpdate = true` 是刻意的——保持 brew 客户端与其线上 API 兼容。
9. **Stage Manager、mru-spaces 关闭** —— 与 yabai 的空间管理冲突。
10. **npm 全局包装进 `~/.local/share/npm`** —— 用户可写前缀，Codex CLI 使用 npm 的 `latest` 标签；activation 脚本顺带修复 `@openai/codex` 平台包缺 `package.json` 和签名的问题。Codex 桌面应用由 `homebrew.nix` 的 `codex-app` cask 更新；本仓库的模型和推理强度在 `.codex/config.toml` 中设置。
11. **包级别改写的实现放在模块层** —— 曾经有三个 `overrideAttrs`（`unity-test` 关测试、`vscode` 补 ripgrep 路径、`claude-code` 抢跑版本），到 2026-09-11 全部核对为**死代码**：上游早就修好了，三个 override 生成的 derivation 与 stock nixpkgs 逐字节相同，已删除。教训有两条，重要性高于这三个包本身：
    - **overlay 会静默腐烂**。`builtins.replaceStrings` 找不到目标时不报错、只是原样返回；`overrideAttrs` 覆盖一个上游已经修好的属性同样悄无声息。`claude-code` 那条更糟——它把版本钉死在 `2.1.220`，nixpkgs 一旦走到 2.2.x，这个"为了抢新版"写的 override 就反过来变成降级锁，而且不会有任何提示。**每次 `nix flake update` 之后要主动验证 overlay 是否还有必要**，方法是比对 drvPath：

      ```bash
      nix eval --raw .#darwinConfigurations.Lonnets-MacBook-Air.pkgs.<pkg>.drvPath
      # 与不带 overlay 的 stock nixpkgs 对比，相同即说明这条 override 已经是死代码
      ```

    - **overlay 的实现放在模块层，flake 只负责接线**。当前 `modules/darwin/documentation-overlay.nix` 将 Home Manager 手册中残留的 nixpkgs store 路径声明替换为锁定 revision 的 GitHub 链接，解决 `options.json` 丢失字符串上下文的警告，并保留手册。由 `flake.nix` 的唯一一次 `import nixpkgs` 加载；不要再通过 `nixpkgs.overlays` 触发第二份包集。ashpipe、omp、ait、agy 均使用上游预编译二进制（`packages/*.nix` + `*-release` flake input），`nix flake update <name>-release` 即可升级，避免本地编译。
12. **`nixpkgs.pkgs` 而不是 `nixpkgs.config` + `nixpkgs.overlays`**（`flake.nix`）—— 后者会让 nix-darwin 自己再 `import nixpkgs` 一次，加上 `let` 里给 formatter/devShell 用的那份，整个 nixpkgs 被求值两遍。改成把已经实例化好的 `pkgs` 传进去，全仓库只剩一份，home-manager 再靠 `useGlobalPkgs` 复用。注意：设了 `nixpkgs.pkgs` 之后 `nixpkgs.config` 会被忽略，`allowUnfree` 要写在 `import nixpkgs` 那里。
13. **Docker：Nix 只管"服务跑不跑"，colima 自己管"VM 长什么样"**（`home-manager/development.nix`）—— 刻意的半托管。
    - **没有 Docker Desktop**。daemon 跑在 `colima` 拉起的 Linux 虚拟机里，Nix 装的是 `colima` + `docker-client`（纯客户端）+ compose/buildx；
    - **`darwin-rebuild switch` 之后不需要再手动跑任何东西**：`launchd.agents.colima` 在 activation 时被 bootstrap，登录时也会自启；
    - **agent 刻意不带任何规格参数**。不给 flag 时 `colima start` 读 `~/.colima/default/colima.yaml`，那才是 CPU / 内存 / 磁盘 / vm-type 的事实来源，用 `colima start --edit` 改，改完不用 rebuild。**一旦在 nix 里写死 `--cpus 4`，VM 规格就被声明式接管了**，那正是不想要的；
    - `~/.colima`、`~/.docker/config.json`、contexts、镜像、卷、容器，rebuild 一概不碰；
    - **`--foreground` + `KeepAlive.SuccessfulExit = false`**：前者让 launchd 真正监管进程（默认的 `colima start` 自己 daemonize，launchd 会误判成启动失败）；后者让崩溃能自动拉起，而手动 `colima stop`（正常退出）不会被立刻拽回来——想省内存仍然停得掉；
    - activation 里那句 `launchctl kickstart`（**不带 `-k`**）补的是一个具体缺口：plist 没变且 agent 仍是 loaded 时，home-manager 不会重新 bootstrap，于是"手动停过 → 再 rebuild"不会把 VM 带回来。kickstart 没跑就起、在跑就什么都不做；加了 `-k` 则会每次 rebuild 杀掉健康的 VM 重来；
    - **`~/.docker` 整个目录 Nix 一个字节都不碰**。不用往 `cli-plugins/` 链 compose/buildx：nixpkgs 的 `docker-client` 是 `makeBinaryWrapper`，已经把两个插件包的 libexec 塞进 `DOCKER_CLI_PLUGIN_EXTRA_DIRS`。验证方法 `DOCKER_CONFIG=$(mktemp -d) docker compose version`，绕开 `~/.docker` 后插件照样解析得到；
    - `colima start` 会自动创建并切换到名为 `colima` 的 docker context，所以不需要设 `DOCKER_HOST`。

    首次 switch 之后 VM 要下载并初始化 Linux 镜像，耗时几分钟且全在后台，进度只能从日志看：

    ```bash
    tail -f ~/Library/Logs/colima.log     # 首次初始化进度
    colima status                          # VM 状态
    launchctl print gui/$(id -u)/org.nix-community.home.colima   # agent 状态
    ```

14. **VS Code 走 cask 而不是 Nix**（`homebrew.nix` 的 `visual-studio-code`）—— 2026-09-11 从 `packages/development.nix` 迁出。理由与 §4.7 的 vesktop 同源，但更硬：**这类扩展靠原地改写 app bundle 生效，和只读的 `/nix/store` 是正面冲突，不是权限配错**。
    - The Doki Theme（`out/ENV.js`）往 `<appRoot>/out/vs/workbench/workbench.desktop.main.css` **追加** CSS，并在同目录留 `.copy` 备份；Custom CSS and JS Loader 则 patch `workbench.desktop.main.js`。两者随后都会让 `out/CheckSumService.js` 重算 `product.json` 的 `checksums`，好压掉"安装已损坏"横幅；
    - 它们的安装向导会提示你 `sudo chown -R $(whoami) /nix/store/...-vscode-*/...`。**不要照做**：store 归 root 只读是 Nix 的核心不变量，而你是 `trusted-users` 成员且跑 daemon 模式，把 store path 交给自己等于开一条本地提权面。何况改完也留不住——vscode 一升级 store path 的 hash 就变，补丁蒸发；迁移前 `vscode-1.101.2` 和 `vscode-1.129.1` **两个 path 都已被改到 `nix-store --verify-path` 报 modified**，正是反复重打补丁的痕迹；
    - **不加 `greedy`**：cask 是 `auto_updates`，`brew bundle` 在 `onActivation.upgrade` 时跳过它，版本交给 VS Code 自己滚。这是有意的——否则 brew 和 VS Code 的自更新器会抢着重写同一个 bundle，把扩展打的补丁冲掉；
    - `code` CLI 不用额外配：cask 自带 binary artifact，链到 `/opt/homebrew/bin/code`，而该目录已在 `shell.nix` 的 PATH 里；
    - 设置和扩展都在 `~/.vscode` 与 `~/Library/Application Support/Code`，跟安装位置无关，迁移不丢；
    - **代价**：vscode 版本不再锁在 `flake.lock` 里。这是换"扩展能用"付的钱，别再想着把它搬回 Nix——搬回去这两个扩展必然失效。

15. **somark K8s 走常驻 SOCKS5 隧道，而不是每次手动起**（`home-manager/development.nix` 的 `launchd.agents.somark-tunnel`）—— 2026-09-17。
    - **为什么是 `-D` 而不是 `-L`**：集群 API 证书的 SAN 是 `eva` / `kubernetes` / `10.96.0.1` / `192.168.7.201` / `192.168.7.200`，**不含 `127.0.0.1`**。端口转发会让 kubectl 去连 `https://127.0.0.1:xxxx`，TLS 必然对不上，只能靠 `tls-server-name` 或 `insecure-skip-tls-verify` 绕。走 SOCKS 则 kubeconfig 里的 `server` 仍写真实地址 `https://192.168.7.200:8443`，**证书校验原样通过，一个绕过都不需要**；
    - **影响面只有这一个集群**：`proxy-url: socks5://127.0.0.1:11080` 写在 `~/.kube/somark-baremetal.yaml` 的 cluster 条目里，不是环境变量。lab 集群和其它所有流量都不经过这条隧道；
    - **多集群并存靠 `KUBECONFIG` 串联**（`shell.nix`）：`~/.kube/config:~/.kube/somark-baremetal.yaml`，`kubectl config get-contexts` 两边都看得到，用 `--context` 或 `use-context` 切；
    - **刻意不加 `-f`**：launchd 要进程留在前台才能监管，ssh 自己 daemonize 会被误判成"启动即退出"然后被 `KeepAlive` 无限重拉（同 §4.13 colima 的 `--foreground`）；
    - **三个 `-o` 各有分工**：`ExitOnForwardFailure=yes` 让端口被占时直接退出交给 `KeepAlive` 重试，而不是留一个连上了却没在转发的假隧道；`ServerAliveInterval=30` + `CountMax=3` 让断网 ~90s 内进程退出才有机会重连，否则 TCP 僵住的表现是 kubectl 长时间挂起而不是报错；`BatchMode=yes` 让 host key 变更这类交互提示直接失败进日志，不在无人看的后台挂死；
    - 用 `/usr/bin/ssh` 而不是 `pkgs.openssh`，为的是走 `~/.ssh/config` 里的 `kepler3` 别名（HostName/Port/User）。身份是无 passphrase 的 `id_ed25519`，正常路径不依赖 ssh-agent；
    - 项目里那个 `somark-tunnel.sh up/down/test` 仍然能用（同一个端口），但**两者不要同时起**——后起的那个会因 `ExitOnForwardFailure` 失败。

    ```bash
    sk get nodes                              # = kubectl --context kubernetes-admin@somark-baremetal
    sk-log                                     # 隧道报错日志
    sk-restart                                 # 重启隧道 agent
    launchctl print gui/$(id -u)/org.nix-community.home.somark-tunnel
    ```

## 5. 新机器引导

很少用到，但要用时必须完整：

1. 装 [Determinate Nix](https://determinate.systems/)，装 Xcode CLT（`xcode-select --install`）。
2. 克隆并首次激活：

   ```bash
   git clone https://github.com/KirisameLonnet/dotfile-darwin.git ~/.config/nixconfig
   cd ~/.config/nixconfig
   sudo nix run nix-darwin/master#darwin-rebuild -- switch --flake .
   ```

   首次 switch 会同时完成：Homebrew 应用与字体安装、npm 全局包安装、yabai/skhd 服务注册。之后日常使用第 1 节的命令即可。

3. **手动授权**（无法声明式完成）：
   - 系统设置 → 隐私与安全性 → **辅助功能**：授权 `yabai`、`skhd`；
   - **屏幕录制**：授权 `yabai`（窗口动画依赖此权限）。
4. 机器本地的密钥放进 `~/.custom-env/*.env`。
5. 如果新机器的 `LocalHostName` 不是 `Lonnets-MacBook-Air`，在 `flake.nix` 中新增/改名 `darwinConfigurations` 条目，或 rebuild 时显式指定 `--flake .#Lonnets-MacBook-Air`。

## 6. 故障排查

| 症状 | 原因与处理 |
| :--- | :--- |
| `filesystem error: in create_hard_link: File exists` | Determinate Nix 的 `auto-optimise-store` 所致。在其配置中关闭；临时绕过：`darwin-rebuild ... --option auto-optimise-store false` |
| 窗口动画不生效 | yabai 缺屏幕录制权限 |
| 快捷键 / 窗口管理无响应 | 先 `wm-status` 看服务状态，`wm-reload` 重启；仍不行则检查辅助功能授权。这两个脚本在 `~/.local/bin/`，由 `ui.nix` 管理 |
| 改了 skhdrc/yabairc 没生效 | 需要 rebuild，不是 `wm-reload`（原因见第 2 节） |
| `too many open files` | maxfiles daemon 未生效，重启后再查 `launchctl limit maxfiles` |
| `cd` 时终端卡住 | 误开了 ashpipe zsh hook 且门户不可达，去掉 `ASHPIPE_ENABLE_ZSH_HOOK` |
| `docker: Cannot connect to the Docker daemon` | colima VM 没起。先 `colima status`，再看 `~/Library/Logs/colima.error.log`；agent 本身的状态用 `launchctl print gui/$(id -u)/org.nix-community.home.colima`。首次 switch 后 VM 要几分钟才初始化好，见 §4.13 |
| `sk`/kubectl 连 somark 超时或 `connection refused` | 隧道 agent 没在跑。`sk-log` 看报错（host key 变更、kepler3 不通都在这里），`sk-restart` 重启；别忘了检查有没有手动的 `somark-tunnel.sh` 占着 11080。见 §4.15 |
| `docker: 'compose' is not a docker command` | 多半是 PATH 上抢到了别的 docker（`which -a docker` 查）。Nix 这个 wrapper 自带插件路径，不依赖 `~/.docker/cli-plugins` |

---

## 附录 A：命令速查

| 操作 | 命令 |
| :--- | :--- |
| 构建并应用 | `sudo darwin-rebuild switch --flake .` |
| 仅构建（不激活） | `darwin-rebuild build --flake .` |
| 检查配置与激活条件 | `sudo darwin-rebuild check --flake .` |
| 校验 flake 输出 | `nix flake check` |
| 格式化 Nix 文件 | `nix fmt` |
| 更新全部 / 单个输入 | `nix flake update` / `nix flake update nixpkgs` |
| 开发 shell（nil、nixfmt、nix-tree） | `nix develop` |
| 窗口管理服务状态 / 重启 | `wm-status` / `wm-reload` |

Flake 输入：`nixpkgs`（unstable）、`nix-darwin`、`home-manager`、以及 `ait-release` / `agy-release` / `omp-release` / [`ashpipe-release`](https://github.com/KirisameLonnet/ashpipe)（上游 release 元数据，非 flake）。

## 附录 B：快捷键（yabai + skhd）

主修饰键 `Alt`，完整定义见 [`config/skhd/skhdrc`](config/skhd/skhdrc)。布局为 BSP、8px 间隙；应用规则（IDE → 空间 1、媒体/设计 → 3、通讯 → 4、系统工具浮动）见 [`config/yabai/yabairc`](config/yabai/yabairc)。

<details>
<summary>展开完整列表</summary>

**焦点与窗口**

| 快捷键 | 功能 |
| :--- | :--- |
| `Alt + H/J/K/L` | 焦点切换（左/下/上/右） |
| `Shift + Alt + H/J/K/L` | 移动（warp）窗口 |
| `Ctrl + Alt + H/J/K/L` | 调整窗口大小 |
| `Shift + Ctrl + Alt + H/J/K/L` | 设置插入方向 |
| `Ctrl + Alt + E` | 均衡窗口尺寸 |
| `Shift + Alt + Space` | 浮动 / 平铺切换 |
| `Alt + F` / `Shift + Alt + F` | 缩放全屏 / 原生全屏 |
| `Alt + E` | 切换分割方向 |
| `Alt + S` | sticky（所有空间可见） |
| `Alt + P` | 画中画 |
| `Alt + Q` | 关闭窗口 |
| `Shift + Alt + C` | 浮动窗口居中（4:4 网格中央 2×2） |

**布局**

| 快捷键 | 功能 |
| :--- | :--- |
| `Ctrl + Alt + A/S/D` | BSP / 堆叠 / 浮动 |
| `Alt + R` / `Shift + Alt + R` | 逆 / 顺时针旋转 |
| `Shift + Alt + X/Y` | 沿 X / Y 轴镜像 |
| `Alt + N` / `Alt + B` | 堆叠内下一个 / 上一个窗口 |

**工作区**

| 快捷键 | 功能 |
| :--- | :--- |
| `Alt + 1…0` | 切换到空间 1–10 |
| `Shift + Alt + 1…0` | 移动窗口到空间 1–10 |
| `Shift + Alt + D` | 新建空间并切换 |
| `Alt + Tab` | 切回最近空间 |

**应用**

| 快捷键 | 功能 |
| :--- | :--- |
| `Alt + Return` / `Shift + Alt + Return` | 打开 kitty / kitty（single-instance） |
| `Alt + W` | Finder「前往文件夹」 |
| `Shift + Ctrl + Alt + R` | 重启 yabai |

</details>

## 附录 C：Shell 别名与函数

<details>
<summary>展开</summary>

| 别名 | 实际命令 |
| :--- | :--- |
| `ls` / `ll` | `eza` / `eza -la` |
| `cat` / `grep` / `find` / `top` | `bat` / `rg` / `fd` / `btop` |
| `vim` / `v` | `nvim` |
| `ssh` / `icat` | `kitten ssh` / `kitten icat` |
| `..` `...` `....` | 逐级向上 `cd` |
| `g` `gs` `ga` `gaa` `gb` `gc` `gcm` `gco` `gd` `gl` `gp` `gpl` | git 系列 |
| `fm` | `nnn` |
| `gemini` / `gm` / `gemini-chat` | `npx @google/gemini-cli` |
| `reload` | `source ~/.zshrc` |
| `showfiles` / `hidefiles` | Finder 显示 / 隐藏隐藏文件 |
| `dsh-restart` / `dsh-log` | 重启 / 跟踪 DeepSeek Harness agent |
| `sk-restart` / `sk-log` | 重启 / 跟踪 somark K8s 隧道 agent（§4.15） |

函数：`mkcd`（建目录并进入）、`extract`（通用解压）、`sk`（= `kubectl --context kubernetes-admin@somark-baremetal`，§4.15）。zsh 为 vi 模式；git 自身另有 `st` `co` `br` `ci` `lg` `unstage` `undo` 等别名（`development.nix`）。

</details>

## 附录 D：环境清单

- **终端**：kitty（JetBrainsMono Nerd Font 14pt，Catppuccin Mocha，80% 不透明 + 背景模糊）、tmux（前缀 `Ctrl+A`）、zellij
- **Shell**：zsh（vi 模式、自动建议、语法高亮）+ Starship 双行提示符 + direnv/nix-direnv + fzf（fd 后端、bat/tree 预览）
- **编辑器**：Neovim = [LazyVim](https://www.lazyvim.org/) + extras（TypeScript / Python / Nix / JSON / Rust），Catppuccin 透明背景，leader 为 `Space`；另有 VS Code（cask，见 §4.14）、vim
- **语言**：Rust（自制工具链 + rust-analyzer）、Go、Node.js 22（+ pnpm，全局目录 `~/.local/share/npm`）、Python 3（+ uv）；嵌入式：arduino-cli、avrdude、picocom、clangd、ispc（Neovim 内 tree-sitter 高亮：`editor/nvim.nix` 注册 `ispc` filetype 并装解析器，Neovim 核心本身不认识 `.ispc` 后缀）
- **AI CLI**：claude-code、github-copilot-cli、opencode、omp（Oh My Pi）、codex（npm）、gemini（npx 别名）
- **容器**：colima（Linux VM，launchd agent 自启）+ docker CLI / compose / buildx / lazydocker；无 Docker Desktop，VM 规格与运行时状态不受 Nix 管理（§4.13）
- **Kubernetes**：kubectl / helm / k9s / kubectx；`KUBECONFIG` 串联 lab 集群与 somark-baremetal，后者经常驻 SOCKS5 隧道访问（§4.15）
- **系统工具**：htop/btop、fastfetch、gnupg、mas、m-cli、nix-tree、nix-output-monitor、WWAN Manager（自定义打包，QDC507 拨号 GUI）
- **macOS 定制**：深色模式、Dock 自动隐藏、快速按键重复、禁用自动大写/智能引号、截图存 `~/Pictures/Screenshots`、Touch ID sudo、四指手势（三指保留给文本选择）

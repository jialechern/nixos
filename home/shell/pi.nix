{
  config,
  osConfig,
  pkgs,
  inputs,
  ...
}:

let
  # ---------------------------------------------------------------------------
  # pi 配置根目录: 上游默认即 ~/.pi/agent; 显式写出, 免得上游改默认时本配置跟着漂移
  # ---------------------------------------------------------------------------
  piConfigDir = "${config.home.homeDirectory}/.pi/agent";

  # ---------------------------------------------------------------------------
  # 项目级插件组 (pi-init / pi-coding)
  #
  # 组定义只在这里维护; home/shell/pi/pi-exts-add.sh 是通用安装器, 不含组名/包名,
  # 组内源由下面的 wrapper 传入。
  # 这些包不进全局 settings.packages, 未装配它们的项目零启动成本:
  #   pi-init    基础集合 (待办 / 子代理 / 网页访问)
  #   pi-coding  编码集合 (LSP 诊断 / 简化), 与基础集合正交, 幂等叠加
  # 装配写入当前项目的 .pi/settings.json; 卸载用 pi-clean。
  # ---------------------------------------------------------------------------
  piGroups = {
    init = [
      # 待办清单 (MIT, juicesharp): todo 工具 + /todos 命令 + 编辑器上方实时面板
      "npm:@juicesharp/rpiv-todo"
      # 子代理: 把任务委托给专注的子会话
      "npm:pi-subagents"
      # 网页访问: 搜索 / 抓取 / GitHub 克隆 / PDF / 视频理解
      # 配置见同目录 web-search.nix (部署为 ~/.pi/agent/web-search.json)
      "npm:pi-web-access"
    ];
    coding = [
      # 实时代码反馈 (LSP 诊断 / linter / autofix)
      "npm:pi-lens"
      # 简单代码审查
      "npm:pi-simplify"
    ];
  };

  # 全局扩展包: settings.packages 引用它; pi-clean 的 wrapper 把它转成 --keep 参数,
  # 避免 -g/-a 删掉 HM 声明的包 (删了下次 activation 也会加回来)。
  globalPackages = [ "npm:pi-zentui" ];

  # 两个插件管理脚本: 只作为实现, 不进 PATH (三个命令见 home.packages)。
  # text 用 readFile 引入, writeShellApplication 在构建期跑 shellcheck, 并按需注入
  # 运行时依赖 (jq / coreutils); 新增脚本文件需先 git add (flake 只包含 git 索引里的文件)。
  piExtsAdd = pkgs.writeShellApplication {
    name = "pi-exts-add";
    runtimeInputs = with pkgs; [ jq ];
    # jq 程序用单引号包裹, 其中的 $s 会触发 SC2016 (误报)
    excludeShellChecks = [ "SC2016" ];
    text = builtins.readFile ./pi/pi-exts-add.sh;
  };

  piExtsClean = pkgs.writeShellApplication {
    name = "pi-exts-clean";
    runtimeInputs = with pkgs; [
      coreutils # realpath
      jq
    ];
    text = builtins.readFile ./pi/pi-exts-clean.sh;
  };

  # ---------------------------------------------------------------------------
  # git push 红线: 只作用于 pi 进程树, 用户自己终端的 git 不受影响。
  # pi 包装脚本注入 GIT_CONFIG_{COUNT,KEY_0,VALUE_0}, 把 pi 环境内的 core.hooksPath
  # 指向下面这份 store hooks, 于是 pi 内任何 git 命令 (bash 工具 / 子代理 / 扩展子进程)
  # 都经此处的 pre-push 检查。
  #   * pre-push: 直接 exit 1, 拦截 pi 会话内的 git push
  #   * 其余 hook: 软链到转发脚本, 仍执行仓库自身生效的 hook —— GIT_CONFIG_* 是命令行级
  #     配置, 会盖掉仓库的 core.hooksPath (husky 等), 不转发则 pi 内的 git commit 会
  #     静默跳过仓库 hook
  # 覆盖不到的绕过面 (只靠 AGENTS.md 红线约束): --no-verify、显式 -c core.hooksPath=…、
  # 清空 GIT_CONFIG_*、send-pack 等不经 push 路径的推送、非 git 工具直连远端。
  # ---------------------------------------------------------------------------
  piGitHookChain = pkgs.writeShellScript "pi-git-hook-chain" ''
    # 转发到仓库自身生效的 hook: 先看仓库/全局配置里的 core.hooksPath, 没有则用 $GIT_DIR/hooks
    hook=''${0##*/}
    repo_hooks=$(env -u GIT_CONFIG_COUNT -u GIT_CONFIG_KEY_0 -u GIT_CONFIG_VALUE_0 \
      git config --get core.hooksPath 2>/dev/null || true)
    if [ -n "$repo_hooks" ]; then
      target="$repo_hooks/$hook"
    else
      common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) \
        || common=$(git rev-parse --git-common-dir 2>/dev/null) || exit 0
      target="$common/hooks/$hook"
    fi
    [ -x "$target" ] || exit 0
    exec "$target" "$@"
  '';

  # 需要链式转发的 hook 名 (githooks(5)), pre-push 除外 (它是拦截本体); 服务端那组
  # (pre-receive 等) 也得列 —— 本地路径作远端时 receive-pack 继承 pi 环境, 不转发会消失
  piGitHookNames = [
    "applypatch-msg"
    "pre-applypatch"
    "post-applypatch"
    "pre-commit"
    "pre-merge-commit"
    "prepare-commit-msg"
    "commit-msg"
    "post-commit"
    "pre-rebase"
    "post-checkout"
    "post-merge"
    "pre-auto-gc"
    "post-rewrite"
    "sendemail-validate"
    "fsmonitor-watchman"
    "p4-changelist"
    "p4-prepare-changelist"
    "p4-post-changelist"
    "p4-pre-submit"
    "post-index-change"
    "reference-transaction"
    "pre-receive"
    "update"
    "proc-receive"
    "post-receive"
    "post-update"
    "push-to-checkout"
  ];

  piGitHookDir = pkgs.runCommandLocal "pi-git-hooks" { } ''
    mkdir -p $out
    ln -s ${pkgs.writeShellScript "pi-pre-push-deny" ''
      echo "本机红线: pi 会话内禁止 git push。需要推送时请让用户在自己的终端手动执行, 不要尝试绕过。" >&2
      exit 1
    ''} $out/pre-push
    for hook in ${pkgs.lib.concatStringsSep " " piGitHookNames}; do
      ln -s ${piGitHookChain} $out/$hook
    done
  '';

in
{
  programs.pi-coding-agent = {
    # 必须启用才会安装软件包并生成配置
    enable = true;

    # 包来源是 flake.nix 的 pi input (上游 flake), 不是 nixpkgs; pname = "pi"、bin/pi 与
    # meta.mainProgram 不变, 所以下面的 wrapProgram 与 extraPackages 无需跟着改。
    # 升级: `nix flake update pi` 后 rebuild (临时钉 rev 的做法见 flake.nix)。
    # 有意不设 selfUpdateCommand / PI_SELF_UPDATE_COMMAND: 它们让 `pi update` 改装别处,
    # 而这里的 pi 在只读 store 里; `pi update --extensions` 不受影响, 扩展仍由 pi 自升级。
    #
    # 包装注入四样东西:
    #   (1) sops 密钥进 pi 进程环境: 直接读密钥文件 (0400/0600), 不再落明文 env 文件;
    #   (2) GIT_CONFIG_* 把 pi 环境的 core.hooksPath 指向 git push 拦截 hooks (见 let 块),
    #       只约束 pi 进程树;
    #   (3) PI_CLIPBOARD_OSC52=1: 复制时除写本地剪贴板外再用 OSC 52 发给终端 (pi 1.2.0
    #       起的环境变量)。pi 只在识别出远程会话时才自带该行为; 本机 tmux 已开
    #       allow-passthrough (home/shell/tmux.nix), 显式打开后 tmux 里的 pi 复制才能到
    #       kitty 的剪贴板。代价是复制文本多经一层终端转发, 纯本地用不到可删这一行;
    #   (4) PI_CODEMODE_MAX_WORKERS=4: codemode worker 池并发上限 (pi 1.4.0 起, 默认 2;
    #       见 docs/environment-variables.md 与 docs/codemode.md 的 Limits)。本机全局开
    #       codemode 且装了进程内子代理 (npm:pi-subagents), 默认 2 个 worker 会排队; 每个
    #       worker 的脚本 VM 上限 256MB, 取 4 最坏多占约 512MB。用不到就删掉回默认。
    #
    # sops.nix 是 pathExists 可选开关, 缺席时 config.sops 整棵选项树不存在, 所以密钥注入
    # 必须在求值期用 `config ? sops` 分支 (与 home.nix 的开关同构); 否则按 README 的无代理
    # 首装流程移走 sops.nix 后, 这里会抛 "attribute 'sops' missing", 连带整个 HM 配置失败。
    # 没有 sops 时包装照做 (hooks 不依赖 sops), 只是拿不到这几个 key (扩展按缺 key 降级),
    # 运行期的缺失守卫 (下方 load_secret) 仍然生效。
    #
    # 有意取舍: 密钥会随 pi 进程进入它派生的所有子进程环境 (包括 bash 工具), 因为联网
    # 搜索/文档查询/GitHub 能力都从进程环境里读 key; 要收紧可改成只给需要的扩展传 env。
    package =
      let
        secretsRun = pkgs.lib.optionalString (config ? sops) ''
          --run '
            # 只在密钥文件存在且非空时导出: 直接 export 空串会覆盖用户已有变量, 并让扩展
            # 抛 environment-empty 而非回退; makeWrapper 以 bash -e 运行, 守卫必须 errexit
            # 安全 (不能以 "&&" 结尾 —— 缺失文件会中止整个 pi 启动)
            load_secret() { local k; k="$(cat "$2" 2>/dev/null || true)"; [ -z "$k" ] || export "$1=$k"; }
            load_secret TAVILY_API_KEY "${config.sops.secrets.tavily.path}"
            load_secret FIRECRAWL_API_KEY "${config.sops.secrets.firecrawl.path}"
            load_secret CONTEXT7_API_KEY "${config.sops.secrets.context7.path}"
            load_secret GH_TOKEN "${config.sops.secrets.github_pull_only_token.path}"
          '
        '';
      in
      pkgs.symlinkJoin {
        name = "pi-coding-agent-wrapped";
        paths = [ inputs.pi.packages.${pkgs.stdenv.hostPlatform.system}.default ];
        buildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/pi \
            --set PI_CLIPBOARD_OSC52 1 \
            --set PI_CODEMODE_MAX_WORKERS 4 \
            --set GIT_CONFIG_COUNT 1 \
            --set GIT_CONFIG_KEY_0 core.hooksPath \
            --set GIT_CONFIG_VALUE_0 ${piGitHookDir} \
            ${secretsRun}
        '';
      };

    # 扩展包的运行时依赖: npm / bun 供 `pi install npm:...` 装扩展用; gh 供 pi-web-access
    # 的 GitHub 能力 (PR/Issue 富字段、私有库、大仓库 API 路径) —— gh 不读 .netrc,
    # 认证靠 sops 注入 pi 进程的 GH_TOKEN。
    extraPackages = [
      pkgs.nodejs
      pkgs.bun
      pkgs.gh
    ];

    # pi 的 agent 目录 (见 let 块的 piConfigDir)
    configDir = piConfigDir;

    # -------------------------------------------------------------------------
    # pi 快捷键 (keybindings.json)
    #
    # 原则: 只写"pi 默认没给, 或默认键要让给别人"的项, 其余吃默认值。一个键要按得动
    # 必须穿过四层: niri(Super+*) → kitty → pi 动作层 → 扩展。kitty 的默认 map
    # (home/desktop/kitty.nix) 占掉 ctrl+shift+* (ctrl+shift+\ 除外) 与
    # alt+f/h/j/k/l/n/p/r/w/x/1-9, alt+s 又是它的 chord 前缀, 所以下面只选两层都空闲的键。
    # 插件自己的键不在这里: rpiv-todo 的 collapseKey、web-search.json 的 shortcuts。
    # -------------------------------------------------------------------------
    keybindings = {
      # 配置 schema 引用 (说明见下方 settings 的同名项)
      "$schema" = "https://pi.dev/schemas/keybindings.schema.json";

      # --- 列表导航 (vim 风格) ---
      # 默认只有 ↑↓; 加上 ctrl+p / ctrl+n 后所有选择列表统一为 vim 键位。代价: 这两个键
      # 本是 app.model.cycleForward / app.session.toggleNamedFilter 的默认值, 故下面一并
      # 改到 ctrl+\ 与 ctrl+,; /resume 里那两个 app.session.* 动作匹配优先于 tui.select.*,
      # 也必须一起让位。
      "tui.select.up" = [
        "up"
        "ctrl+p"
      ];
      "tui.select.down" = [
        "down"
        "ctrl+n"
      ];

      # --- 会话选择器 (/resume) 专用键 ---
      # 默认 ctrl+p (切换路径显示) / ctrl+n (仅命名会话过滤), 与上面的列表导航撞键且
      # 匹配优先级更高; 改到 ctrl+. / ctrl+, (pi 与 kitty 两层都空闲)
      "app.session.togglePath" = "ctrl+."; # 切换路径显示
      "app.session.toggleNamedFilter" = "ctrl+,"; # 仅显示命名会话

      # --- 模型循环 ---
      # 默认 ctrl+p / shift+ctrl+p: 前者已让给列表导航, 后者在 kitty 层是 chord 前缀,
      # 故改用两层都空闲的 ctrl+\ / ctrl+shift+\
      "app.model.cycleForward" = "ctrl+\\"; # 循环到下一个模型
      "app.model.cycleBackward" = "ctrl+shift+\\"; # 循环到上一个模型

      # --- 思考块折叠 ---
      # 默认 ctrl+t, 改用 ctrl+f (两层都空闲)。ctrl+f 同时是 tui.editor.cursorRight 的
      # 默认键, 谁优先没有明文 (docs/keybindings.md 只写了 fullscreen 组优先于 editor);
      # 若实测"光标右移"胜出, 换回 ctrl+t 即可 —— 两种情况都不丢功能 (方向键 right 仍在)。
      "app.thinking.toggle" = "ctrl+f"; # 折叠/展开思考块

      # --- 显式禁用 ---
      # 全屏转录搜索 (本机 tuiMode = "regular", 该动作惰性)。默认 ctrl+shift+f 与
      # rpiv-todo 的面板折叠键同键, 而它不在 pi 的"扩展不许抢"保留清单里 ⇒ 会被扩展
      # 抢走并每次启动告警; 且该键在 kitty 层被 toggle_fullscreen 拦截, 本来按不到。
      # 置空 = 不绑键, 无冲突无告警。
      "tui.altScreen.search" = [ ];
    };

    # -------------------------------------------------------------------------
    # 自定义模型 (models.json)
    # providers 留空: 内置目录已覆盖当前所用模型 (deepseek-flash 的 contextWindow /
    # maxTokens / 思考档位 / cost 都在内置条目里, 认证由 /login deepseek 写 auth.json)。
    # 只有 pi.dev 远程目录尚未收录新模型时, 才在这里加 provider 条目 (baseUrl / api /
    # models[...]); 字段级参考 https://pi.dev/docs/latest/models-configuration。
    # 内置 provider 只写 baseUrl 即可整体走代理 (模型列表与认证不变), 比 settings.httpProxy 更细。
    # -------------------------------------------------------------------------
    models = {
      # 配置 schema 引用 (说明见下方 settings 的同名项)
      "$schema" = "https://pi.dev/schemas/models.schema.json";

      providers = { };
    };

    # -------------------------------------------------------------------------
    # settings.json 可写 (上游 HM 模块的开关, 不是 pi 的 settings 键)
    #
    # pi 要把运行期状态 (lastChangelogVersion 等) 写回 settings.json, 只读 store 软链
    # 会让升级 changelog 永不显示、每次启动都被当成首次安装。打开后 activation 把该文件
    # 变成真实可写文件 (mode 600): 声明值优先, packages 按包身份合并, 其余键原样保留。
    # 代价: 删掉的声明不会从磁盘消失 (需手动清理), 注释与格式不保留, 数组型键每次
    # activation 整段覆盖; 切回只读软链前需先手动删掉该文件 (否则软链会撞文件)。
    # -------------------------------------------------------------------------
    mutableSettings = true;

    # -------------------------------------------------------------------------
    # pi 全局设置 (settings.json, 含全局扩展包; 上面的 mutableSettings 打开后为可写文件)
    # -------------------------------------------------------------------------
    settings = {
      # 配置 schema 引用 (见 https://pi.dev/schemas/): 编辑器据此校验与补全, 也记下本配置
      # 按哪版 schema 写; pi 运行时不校验该文件, 未知键会被忽略。
      "$schema" = "https://pi.dev/schemas/settings.schema.json";

      # --- 模型与思考 ---
      defaultProvider = "deepseek";
      defaultModel = "deepseek-flash";
      defaultThinkingLevel = "high";

      # --- 模型作用域 ---
      # 限定"启动选择"与 ctrl+\ 循环的模型集合 (= /scoped-models 显示的那份)。匹配是大小写
      # 不敏感的 minimatch, 对 "provider/modelId" 与裸模型 id 各试一次, 所以 provider 前缀
      # 即可; 临时换模型改这里后 rebuild, 或用 /scoped-models 做会话级调整。
      enabledModels = [
        "deepseek/*"
        "zai-coding-cn/*"
      ];

      # 每个模型的起始思考等级 (键为 provider/modelId, 优先于 defaultThinkingLevel)。
      # 只写两家模型都支持的档位; 显式写出后切换模型不会被全局默认值带偏。
      modelThinkingLevels = {
        "deepseek/deepseek-flash" = "high";
        "zai-coding-cn/glm-5.3-flash" = "high";
      };

      # 转录区提示: 1.6.1 起 showCacheMissNotices 拆成四个独立开关 (默认全关), 四个全开即
      # 旧单开关的等价行为。deepseek 的 cacheRead 单价 $0.006/M 而输入 $0.3/M (约 1/50),
      # 值得观察命中情况。
      notices = {
        cacheMisses = true; # 响应重新计费了很大一部分 prompt 缓存
        cacheWarming = true; # 缓存预热的开销
        compactionCosts = true; # 压缩与分支摘要的开销
        reasoningDrops = true; # 供应商从请求里丢掉 reasoning 项
      };

      # --- UI 与显示 ---
      # system (内置默认): 运行时从终端取前景/背景/ANSI 调色板生成配色, 并按 WCAG 4.5:1
      # 自动调明度。kitty 本身就是 Catppuccin Mocha, 让 pi 跟随终端即可, 不再维护自定义
      # 主题文件。要精确控制各角色配色 (如 mauve 强调) 可再放回自定义主题。
      theme = "system";
      # 显式钉住 regular: 1.0.0 起 pi 默认改为 fullscreen, 写出该键保证升级后 TUI 仍用
      # 终端原生滚动回滚; 要体验全屏改成 "fullscreen" 即可。
      tuiMode = "regular";

      # 仅 fullscreen 模式下的滚轮每格行数 (1-100 或 "auto"); 当前 regular 下惰性,
      # 保留以便以后试验全屏。
      fullscreenWheelScrollLines = 4;

      # 启动横幅: "header" 只保留 logo/版本/按键提示, 隐藏模型范围行与已加载资源清单。
      quietStartup = "header";

      # 升级后的 changelog 折叠成一行 (pi 自身与带 CHANGELOG 的扩展包); 生效前提是
      # settings.json 可写 (见上方 mutableSettings)。
      collapseChangelog = true;

      # 遥测: pi 1.7.0 移除了安装/更新上报与开关 (enableInstallTelemetry / PI_TELEMETRY),
      # provider 归属头改为无条件发送, 已无从配置, 故此处不声明。

      # kitty 标签页显示进度 (OSC 9;4)
      terminal.showTerminalProgress = true;

      # 内容收缩时清掉残行 (默认 false), 只影响观感。
      terminal.clearOnShrink = true;

      # --- 自动压缩 (取值即官方默认, 见 docs/settings.md 的 Compaction 表) ---
      compaction = {
        enabled = true;
        reserveTokens = 16384; # 空闲上下文低于该值即触发压缩
        keepRecentTokens = 20000; # 保留不摘要的最近 token
      };

      # --- 重试 (取值即官方默认, 见 docs/settings.md 的 Network and retries 表) ---
      retry = {
        enabled = true;
        maxRetries = 3;
      };

      # --- 网络代理 (可选) ---
      # 访问海外 API 时启用, 指向本机代理 (地址见 modules/proxy.nix 的 machine.proxy.httpUrl);
      # pi 会将其应用为 HTTP_PROXY / HTTPS_PROXY。只能在 agent 目录级 settings 配置
      # (docs/settings.md: "Can only be set in agent-directory settings"), 项目级不可覆盖。
      # httpProxy = "http://127.0.0.1:<端口>";

      # --- 内置扩展开关 ---
      # 内置扩展为 builtin:mcp / builtin:llama.cpp / builtin:codemode / builtin:tool-search,
      # 默认全加载; 本机不用本地 GGUF 模型 (/llama), 故禁用 llama.cpp。"-" 前缀禁用,
      # "+" 显式启用; 项目级 settings 可覆盖本项。
      extensions = [ "-builtin:llama.cpp" ];

      # --- 全局扩展包 (settings.packages) ---
      # 与项目级 pi-init / pi-coding 的分工: 这里声明的包对所有项目生效、每次启动都加载;
      # 只有部分项目要的能力 (piGroups 里的包) 仍走 pi-init / pi-coding 按项目装配。
      #
      # 列表来自 let 块的 globalPackages (pi-clean 的 --keep 见该处注释)。
      #
      # pi-zentui (终端 TUI 皮肤): 编辑器 / 用户消息样式 / Working 行 / Starship 风格页脚
      # 等组件各自独立开关, 交互配置命令 /zentui。上游节奏快且有 pi 版本矩阵 CI, 故不锁
      # 版本: 启动时经 npmCommand 的镜像源安装/复用 ~/.pi/agent/npm, `pi update --extensions`
      # 可升级; 要钉就改 globalPackages 里的值 (唯一列表), 代价是升级需改该列表后 rebuild。
      # 配置本体见 ./pi/extensions/zentui.nix (部署为 ~/.pi/agent/zentui.json)。
      packages = globalPackages;

      # --- 默认工具集 ---
      # builtin:codemode 注册的 codemode 工具默认 inactive, 这里显式打开试水 (MCP 服务器以
      # codemode 暴露时 pi 也会自动激活它)。"+" 表示在默认的 read/bash/edit/write 上追加
      # 而非替换。
      # 代价: 每次请求的稳定前缀约 +500 token (1.1.0 实测 499; 缓存命中后可忽略);
      # 收益: 脚本内并行调工具、先把大输出过滤再回传, 接 MCP 后其工具不占声明位。
      # 并发: 一个 pi 进程内所有会话共享 worker 池 (默认 2), 满员时脚本按到达顺序排队,
      # 最多等 60s 或等到脚本自己的 timeout_ms; 本机已用 PI_CODEMODE_MAX_WORKERS=4 放宽。
      # 参考 docs/codemode.md; 不满意就删掉本项 (或写 [ "-codemode" ]) 后 rebuild。
      defaultTools = [ "+codemode" ];

      # --- npm 镜像 ---
      # pi 查找/安装 npm 扩展 (含 pi-init / pi-coding 装到项目的扩展) 时使用; 写进配置就
      # 不依赖 ~/.npmrc。地址来自 modules/proxy.nix 的 machine.proxy.npmRegistry (经 osConfig),
      # 换镜像只改那一处。
      npmCommand = [
        "npm"
        "--registry=${osConfig.machine.proxy.npmRegistry}"
      ];
    };

    # -------------------------------------------------------------------------
    # AGENTS.md: 全局上下文 (作用于所有项目)
    # 文档: https://pi.dev/docs/latest/quickstart (Give pi project instructions)
    # 修改后需 /reload 或重启生效
    # -------------------------------------------------------------------------
    context = ./pi/AGENTS.md;
  };

  # ---------------------------------------------------------------------------
  # home.file: 扩展配置
  # 凡用 builtins.toJSON 生成的 json 都是声明式只读 (指向 store 的软链), 在 pi 内改不会
  # 落盘; 数据源在 ./pi/extensions/*.nix, 改配置请改数据文件后 rebuild。
  # 例外: ~/.pi/agent/settings.json 由 HM 按 mutableSettings 合并成可写文件 (见上文)。
  # ---------------------------------------------------------------------------
  home.file = {
    # pi-web-access 搜索配置 (数据在 ./pi/extensions/web-search.nix, 带键级注释与出处);
    # 凭据复用 sops 注入的 $TAVILY_API_KEY / $FIRECRAWL_API_KEY, 请求时解析。
    ".pi/agent/web-search.json".text = builtins.toJSON (
      import ./pi/extensions/web-search.nix {
        fakeIpRanges = osConfig.machine.proxy.fakeIpRanges;
      }
    );

    # rpiv-todo 配置: 折叠面板的快捷键。默认 ctrl+shift+t, 本机为 ctrl+shift+f —— 两者
    # 都被 kitty 拦截 (new_tab / toggle_fullscreen), pi 收不到, 折叠功能目前实际不可用;
    # 换成 alt+t / alt+o (kitty 层空闲) 即可恢复。pi 侧已把同键的 tui.altScreen.search
    # 置空, 所以这里不产生扩展抢键告警。
    # 文档: https://github.com/juicesharp/rpiv-mono/tree/main/packages/rpiv-todo
    ".config/rpiv-todo/config.json".text = builtins.toJSON {
      collapseKey = "ctrl+shift+f";
    };

    # pi-zentui 配置 (包在 settings.packages 里, 数据在 ./pi/extensions/zentui.nix)。
    # ⚠ 部署为**只读**软链, 而 zentui 把配置文件当状态: /zentui 面板的每次改动都会原子
    # 重写该文件 (先 realpath 解析软链), 所以在软链上保存会失败 —— 面板仍可打开/预览/试切,
    # 只是不落盘、不崩 (官方: "Saves fail without changing active settings"),
    # "Migrate component selections" 同理, 每次试写会在转录里打两行 EROFS 错误。
    # 改配置 = 改 ./pi/extensions/zentui.nix → rebuild。
    # 想临时试新值: rm ~/.pi/agent/zentui.json (删掉软链), zentui 会自己在原路径建可写
    # 文件; 试好后把内容搬回 ./pi/extensions/zentui.nix 再 rebuild。
    # 备选 (若宁要可写面板): 改用 home.activation + cp -n 只播种初值, 代价是 nix 与磁盘
    # 状态开始漂移; 届时把本项从 home.file 移走即可。
    ".pi/agent/zentui.json".text = builtins.toJSON (import ./pi/extensions/zentui.nix);
  };

  # ---------------------------------------------------------------------------
  # 插件管理命令: 两个脚本 + 三个 wrapper
  #
  # 脚本只作为实现 (不进 PATH):
  #   pi-exts-add.sh    pi-init / pi-coding 共用; 组内源由 wrapper 作为参数传入
  #   pi-exts-clean.sh  pi-clean 使用; globalPackages 由 wrapper 转成 --keep 传入
  # 语义见两个脚本头部注释; 全局写入依赖上面的 mutableSettings = true。
  # ---------------------------------------------------------------------------
  home.packages = [
    (pkgs.writeShellScriptBin "pi-init" ''
      exec ${piExtsAdd}/bin/pi-exts-add ${pkgs.lib.escapeShellArgs piGroups.init} "$@"
    '')
    (pkgs.writeShellScriptBin "pi-coding" ''
      exec ${piExtsAdd}/bin/pi-exts-add ${pkgs.lib.escapeShellArgs piGroups.coding} "$@"
    '')
    (pkgs.writeShellScriptBin "pi-clean" ''
      exec ${piExtsClean}/bin/pi-exts-clean ${pkgs.lib.concatMapStringsSep " " (
        p: "--keep ${pkgs.lib.escapeShellArg p}"
      ) globalPackages} "$@"
    '')
  ];

  # ---------------------------------------------------------------------------
  # shell 别名
  # ---------------------------------------------------------------------------
  home.shellAliases = {
    ag = "pi";
  };
}

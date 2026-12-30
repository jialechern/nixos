{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

# DeepSeek Harness (dsh) —— Web UI + 常驻 systemd user unit
#
# 上游状态: developer preview, 明示会有破坏性兼容变更, 且未做安全审计
# (仓库 SAFETY.md)。它跑模型生成的命令、可访问网络/文件, 因此本单元有意:
#   - 只绑回环 (dsh 默认, 且拒绝 --host 0.0.0.0), 不开防火墙端口;
#   - 不注入代理: 需要时手动加 Environment, 否则模型跑的命令也能读到代理 URL;
#   - 不启用 linger: 随 niri 的 graphical-session.target 起停, 故纯 TTY/SSH
#     (无图形会话) 时不启动; 要支持那种用法见下方 Install 注释。
# 远程访问请用 SSH 端口转发, 不要改防火墙。
#
# Web UI 地址每次启动时打印在 user journal 中 (token 逐进程生成, 重启即失效;
# 已认证浏览器的 cookie 仍有效: 签名密钥落盘, 默认 30 天, host-only);
# 取本次启动的带 token 地址 (只输出 URL; 必须先确认 unit active ——
# 未运行时输出不可靠, 可能为空也可能返回上一次过期 token; 刚重启尚未
# 播报时输出为空, 稍后重试):
#   unit=deepseek-harness.service
#   systemctl --user is-active --quiet "$unit" && journalctl --user -u "$unit" \
#     "_SYSTEMD_INVOCATION_ID=$(systemctl --user show -p InvocationID --value "$unit")" \
#     -o cat --no-pager | grep -oE 'https?://[^[:space:]]*token=[^[:space:]]*' | tail -n 1
#
# 关键路径 (都由 dsh 自己创建/写入, 不可用 home.file 管理):
#   $DSH_HOME = ~/.dsh          默认家目录
#   ~/.dsh/.credentials.yaml    API key 与 cookie 签名密钥明文落盘 (key 在 Web UI 里填)
#   ~/.dsh/profiles/web/        web profile 的 cordis.patch.yml 与插件
#   ~/.dsh/logs/                启动失败诊断报告
let
  # dsh 本体: home.packages 与 systemd 单元的 ExecStart 共用这一个绑定。
  # 取自社区 flake (见 flake.nix 的 deepseek-harness 输入) 的官方 runtime;
  # 不用 overlay 是因为本仓只有这里消费它。
  dsh = inputs.deepseek-harness.packages.${pkgs.stdenv.hostPlatform.system}.dsh;
in
{
  # dsh wrapper 已把 runtimeDeps (含 bubblewrap) 注入 PATH。
  home.packages = [ dsh ];

  systemd.user.services.deepseek-harness = {
    Unit = {
      Description = "DeepSeek Harness Web UI (dsh web)";

      # dsh 的 open-in-app 用自身环境启动 kitty 等 GUI 程序, 因此必须等 niri 把
      # WAYLAND_DISPLAY / DISPLAY / XDG_CURRENT_DESKTOP / DBUS 地址导入 systemd
      # user manager 之后再启动 (niri 在激活 graphical-session.target 之前完成);
      # 挂 default.target 会先于 niri 启动, 点“用 kitty 打开”将立刻失败。
      # 不写 Environment=WAYLAND_DISPLAY=...: socket 名由 niri 决定, 硬编码在
      # wayland-1 被占用时会失效; 交给 graphical-session.target 继承。
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];

      # 只监听回环, 不依赖网络就绪, 故不写 After=network-online.target
    };

    Service = {
      # dsh web 是前台常驻进程: 启动后打印一行带 token 的 URL
      # (packages/bundle/web-app/src/index.ts), 一直服务到被终止;
      # SIGTERM 被当作普通停止请求, 退出码 0 (apps/cli/src/profile-boot.ts)。
      # 所以必须是 simple/前台 —— Type=forking 或套一层后台脚本都会让
      # systemctl stop/restart 失效 (停掉的只是包装进程)。
      Type = "simple";

      # Web UI 的默认 workspace 与沙箱策略的 workspaceRoot 都取自进程 cwd
      # (base bundle: workspaceRoot: process.cwd()), 即本行决定 agent 能写哪里:
      # 整个 ~/Projects 树 (含其中已有的各项目), 而非一个专用空目录。
      # 故意不设 $HOME: 那等于把整个家目录交给 workspace-write 沙箱。
      # 路径取自 home.nix 的 xdg.userDirs.projects (默认 ~/Projects)。
      WorkingDirectory = config.xdg.userDirs.projects;

      # --no-open: 服务没有浏览器, 不加的话每次启动都尝试打开默认浏览器并失败。
      # 端口与监听地址保持上游默认 (127.0.0.1:3080), 因此不写 --port / --host。
      ExecStart = "${lib.getExe dsh} web --no-open";

      Restart = "on-failure";
      RestartSec = 3;

      # 0.4.0-rc.2 起 write/apply_patch 新建文本文件默认请求 0644 (受 umask 限制),
      # 会覆盖此前 0600 的行为; 显式 0077 保持仅属主可读 (dsh 自身敏感文件本已
      # 由 dsh 显式建 0600; profiles/ 目录权限仍为 755, 不由此项改变)。
      UMask = "0077";
    };

    Install = {
      # 随 niri 图形会话起停; 纯 TTY/SSH 无图形会话时不启动。若要支持那种用法,
      # 改回 default.target 并给 Service.Environment 补上 WAYLAND_DISPLAY 等变量
      # (理由见上方 Unit 注释)。
      WantedBy = [ "graphical-session.target" ];
    };
  };
}

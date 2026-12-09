{ ... }:

{
  # 系统级 locale 见 modules/time-zone_and_language.nix (LC_MESSAGES 保持 en_US,
  # TTY/SSH 消息英文)。这里只设置 systemd 用户会话的环境变量
  # (~/.config/environment.d): gettext 优先读 LANGUAGE, 让图形会话 (niri/waybar、
  # GNOME Calendar、EDS、提醒守护进程) 显示中文。
  # 不要改成 home.sessionVariables: 那会经 hm-session-vars.sh 泄漏到所有 shell。
  # 已登录的会话需重新登录才会生效。
  systemd.user.sessionVariables.LANGUAGE = "zh_CN:en";
}

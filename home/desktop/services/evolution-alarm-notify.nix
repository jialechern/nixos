{ pkgs, ... }:

{
  # EDS 自带 evolution-alarm-notify.service，但默认不启用；autostart 文件
  # 又带 X-systemd-skip=true 被 xdg-autostart 跳过（上游按 GNOME 会话设计）。
  # niri 下两者都不生效，故像 polkit-agent.nix 一样自建同名单元并启用
  # （~/.config/systemd/user 优先级更高，会覆盖自带的那份）。
  systemd.user.services.evolution-alarm-notify = {
    Unit = {
      Description = "Events and Tasks Reminders";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };

    Service = {
      # Type=dbus: 拿到 org.gnome.Evolution-alarm-notify 总线名才算启动成功;
      # RestartSec=5 避免失败后立即重启形成快速循环。
      Type = "dbus";
      BusName = "org.gnome.Evolution-alarm-notify";
      ExecStart = "${pkgs.evolution-data-server}/libexec/evolution-data-server/evolution-alarm-notify --autostart";
      Restart = "on-failure";
      RestartSec = 5;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}

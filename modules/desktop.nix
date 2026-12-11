{ config, lib, pkgs, ... }:

{
  # --- 合成器与桌面环境 ---
  # programs.niri 还负责: session 注册/用户单元、gnome-keyring、swaylock 的 pam、
  # dconf、xdg-autostart, 以及 portal 的后端与接口路由
  programs.niri = {
    enable = true;

    # portal 的 FileChooser 交给 gtk 后端 (与 Thunar 一致, 也不拖入 nautilus)
    useNautilus = false;
  };

  services.greetd = {
    enable = true;

    # TUI greeter: 避免 systemd 启动日志打断界面
    useTextGreeter = true;

    settings = {
      # 不用 initial_session (它是免密自动登录), 只留 greeter + default_session
      default_session = {
        # --cmd 指定登录后启动的会话; 用绝对路径, 不依赖 greetd 的 PATH
        # (它只是默认会话, 仍可在登录界面的会话菜单里手动改选 —— 如 gamescope session;
        #  tuigreet(1): "--cmd ... can be overridden by manual selection within tuigreet")
        command = "${lib.getExe pkgs.tuigreet} --time --remember --cmd ${lib.getExe' config.programs.niri.package "niri-session"}";
        user = "greeter";
      };
    };
  };

  security.polkit.enable = true;

  # --- pam 与 gnome-keyring ---
  services.gnome.gnome-keyring.enable = true;

  security.pam.services.greetd.enableGnomeKeyring = true;
  security.pam.services.login.enableGnomeKeyring = true;

  # --- 日历后端 ---
  # GNOME Calendar 只是前端，事件存在 Evolution Data Server (EDS) 里。
  # niri 不是 GNOME 会话，必须显式开启：模块会把 EDS 放进系统 profile，
  # EDS 的 D-Bus 服务（Calendar8 / Sources5）与 systemd user 单元
  # （evolution-calendar-factory / source-registry）才会被注册。
  # 不开时 Calendar 看不到日历源，也无法新建事件。
  # dconf 由 programs.niri 开启 (wayland-session.nix 的 mkDefault)；keyring 见上方。
  # 不启用 programs.evolution（整套邮件客户端）与 gnome-online-accounts（在线日历）。
  services.gnome.evolution-data-server.enable = true;

  # --- 屏幕共享与文件选择 ---
  # 后端与接口路由交给 nixpkgs 的 programs.niri (生成 /etc/xdg/xdg-desktop-portal/
  # niri-portals.conf: gnome+gtk 后端, Secret 交 gnome-keyring);
  # 不要再写 xdg.portal.config —— ~/.config 下的同名文件会整体覆盖系统那份
  xdg.portal = {
    enable = true;
    # xdg-open 走 portal (FHS 沙箱等场景下更可靠)
    xdgOpenUsePortal = true;
  };

  #  启用 X11 窗口系统
  # services.xserver.enable = true;
}

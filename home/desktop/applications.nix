{ pkgs, ... }:

{
  home.packages = with pkgs; [
    # --- 文件管理器及其插件 ---
    thunar
    thunar-archive-plugin
    thunar-volman
    tumbler # 缩略图服务
    ffmpegthumbnailer # 视频缩略图
    gnome-keyring # 密码管理
    gvfs # 核心挂载服务 (包含 smb 支持)

    # --- 音视频流媒体 (PipeWire 相关工具) ---
    pavucontrol # 音量控制面板
    playerctl # 媒体控制命令行 (niri 常用)
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-libav

    # --- 桌面工具 ---
    brightnessctl # 亮度控制
    overskride # 蓝牙管理
    # 网络连接编辑器: waybar 的 network 右键与 niri 绑定调用。该包同时提供
    # nm-connection-editor 与 nm-applet; 系统层不再开 programs.nm-applet。
    networkmanagerapplet
    # Xwayland 访问控制 (podman GUI / sudo 图形程序临时放行), 仅图形会话需要
    xhost
    loupe # 图片查看器
    gnome-calendar # 时钟右键打开的日历 (事件存 EDS)
    libnotify # 通知库
    # Firefox 由 home/desktop/firefox.nix 安装和管理
    seahorse # 图形化 keyring 管理工具
    keepassxc # 密码管理器
    otpclient # 临时密码生成(双因素认证)工具
    anki-bin # 间隔重复记忆卡片 (官方预编译版)

    # --- 字体、主题与图标 ---
    # GTK 主题与图标不在这里装: `home/desktop/gtk.nix` 通过 gtk.theme.package /
    # gtk.iconTheme.package 声明, HM 会把这些包自动加进 home.packages
    # (home-manager/modules/misc/gtk/default.nix); 两处重复声明参数相同时今天无差异,
    # 但将来只改一处的 override 会静默不生效 —— 2026-10-04 复评 P2-B5
    # noto 字体 (cjk-sans / color-emoji) 由系统层 fonts.packages 统一提供,
    # 见 modules/input-method_and_font.nix, 此处不再重复安装

    # --- Latex && Typst 环境 ---
    typst
    texliveFull

    # --- 虚拟机 ---
    virt-manager
  ];
}

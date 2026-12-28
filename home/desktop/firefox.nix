{
  config,
  lib,
  osConfig,
  ...
}:

let
  proxy = osConfig.machine.proxy;
  profileDir = "${config.xdg.configHome}/mozilla/firefox/nix-managed";
in
{
  programs.firefox = {
    enable = true;

    # 语言包由 Firefox policy 在运行时下载；语言选择见下方 intl.locale.requested。
    languagePacks = [ "zh-CN" ];

    # home.stateVersion 仍为 25.11，HM 默认 configPath 是旧的 ~/.mozilla/firefox。
    # 显式 pin 到实际目录，并让 wrapper 导出 MOZ_APP_DATA；即使升到 26.05
    # 也保留：那时默认值变成 .config/mozilla/firefox，删掉 pin 会失去
    # MOZ_APP_DATA，HM 与 Firefox 可能分叉到不同的 profile 根。
    configPath = "${config.xdg.configHome}/mozilla/firefox";

    profiles.default = {
      id = 0;
      isDefault = true;

      # 新建由 HM 管理的 profile；不复用旧的随机 profile 目录名。
      path = "nix-managed";

      # 这些值写入 user.js，Firefox 每次启动都会重新读取；改值会生效，但删除
      # 或注释某项不会回到 Firefox 默认值（旧值仍在 prefs.js，需在 about:config
      # 里 reset）。
      settings = {
        # 语言：中文优先、英文回退；langpack 由上面的 languagePacks 安装。
        "intl.locale.requested" = "zh-CN,en-US";

        # HTTP 与 HTTPS 共用当前后端的 Mixed Port；总开关关闭时 Firefox 不走
        # HTTP 代理（若启用 TUN，流量仍可能被系统层接管）。
        "network.proxy.type" = if proxy.enable then 1 else 0;
        "network.proxy.http" = proxy.clientHost;
        "network.proxy.http_port" = proxy.httpPort;
        "network.proxy.ssl" = proxy.clientHost;
        "network.proxy.ssl_port" = proxy.httpPort;
        # 保留契约里的本机直连地址；.aixuexi.com/.xiaogj.com 只用于 Firefox
        # 本地 bypass，不提升到 machine.proxy.noProxy（否则会影响 nix-daemon、
        # steam、curl 等所有消费者）。
        "network.proxy.no_proxies_on" =
          "${proxy.noProxyString},.aixuexi.com,.xiaogj.com";
        # 旧配置使用 HTTP 代理覆盖 HTTPS；这里端口一致，保留原偏好。
        "network.proxy.share_proxy_settings" = true;
        # 明确关闭 DoH/TRR，继续使用系统 DNS，避免绕过 mihomo/TUN 的 DNS 策略。
        "network.trr.mode" = 5;

        # --- 新标签页 / 下载 / 书签 ---
        "browser.newtabpage.activity-stream.feeds.topsites" = false;
        "browser.newtabpage.activity-stream.newtabWallpapers.user.enabled" = true;
        "browser.newtabpage.activity-stream.newtabWallpapers.wallpaper" = "firefox-b";
        "browser.download.useDownloadDir" = false;
        "browser.download.lastDir" = config.xdg.userDirs.download;
        "browser.bookmarks.showMobileBookmarks" = false;
        "browser.toolbars.bookmarks.showOtherBookmarks" = false;
        "browser.ctrlTab.sortByRecentlyUsed" = true;

        # --- 隐私 / WebRTC ---
        "dom.security.https_only_mode" = true;
        "media.peerconnection.enabled" = false;

        # --- 侧栏 ---
        "sidebar.main.tools" = "aichat,syncedtabs,history,bookmarks,passwords";
        "sidebar.position_start" = false;
        "sidebar.verticalTabs" = true;
        "sidebar.visibility" = "expand-on-hover";
      };
    };
  };

  # Firefox 自建 profile 是 0700，HM 创建的父目录通常是 0755；在
  # linkGeneration 后收紧，避免 places/cookies/logins 对其他本地用户可读。
  home.activation.firefoxProfileMode = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    if [[ -d ${lib.escapeShellArg profileDir} ]]; then
      run chmod 700 ${lib.escapeShellArg profileDir}
    fi
  '';
}

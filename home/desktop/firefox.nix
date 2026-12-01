{
  config,
  osConfig,
  ...
}:

let
  proxy = osConfig.machine.proxy;
in
{
  programs.firefox = {
    enable = true;

    # 语言包由 Firefox policy 在运行时下载；语言选择见下方 intl.locale.requested。
    languagePacks = [ "zh-CN" ];

    # 当前 Firefox 使用 XDG 配置目录，而 HM 的默认 configPath 仍是旧的
    # ~/.mozilla/firefox；显式指向实际目录，避免 HM 管理到另一个 profile 根。
    configPath = "${config.xdg.configHome}/mozilla/firefox";

    profiles.default = {
      id = 0;
      isDefault = true;

      # 新建由 HM 管理的 profile；不复用旧的随机 profile 目录名。
      path = "nix-managed";

      # 这些值写入 user.js，Firefox 每次启动都会重新读取，升级不会覆盖。
      settings = {
        # 语言：中文优先、英文回退。
        "intl.locale.requested" = "zh-CN,en-US";
        "intl.locale.matchOS" = false;
        "general.useragent.locale" = "zh-CN";

        # HTTP 与 HTTPS 共用当前后端的 Mixed Port；总开关关闭时 Firefox 也直连。
        "network.proxy.type" = if proxy.enable then 1 else 0;
        "network.proxy.http" = proxy.clientHost;
        "network.proxy.http_port" = proxy.httpPort;
        "network.proxy.ssl" = proxy.clientHost;
        "network.proxy.ssl_port" = proxy.httpPort;
        # 保留契约里的本机直连地址，并追加旧 Firefox 配置中的自定义域名。
        "network.proxy.no_proxies_on" =
          "${proxy.noProxyString},.aixuexi.com,.xiaogj.com";
        # 旧配置使用 HTTP 代理覆盖 HTTPS；这里端口一致，保留原偏好。
        "network.proxy.share_proxy_settings" = true;
        # 明确关闭 DoH/TRR，继续使用系统 DNS，避免绕过 Clash/TUN 的 DNS 策略。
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

        # --- 隐私 / 表单 / WebRTC ---
        "dom.forms.autocomplete.formautofill" = true;
        "dom.security.https_only_mode" = true;
        "media.peerconnection.enabled" = false;
        "privacy.clearOnShutdown_v2.formdata" = true;

        # --- 界面 / 主题 / 侧栏 ---
        "browser.theme.toolbar-theme" = 0;
        "browser.urlbar.placeholderName" = "Google";
        "browser.urlbar.placeholderName.private" = "Google";
        "sidebar.main.tools" = "aichat,syncedtabs,history,bookmarks,passwords";
        "sidebar.position_start" = false;
        "sidebar.verticalTabs" = true;
        "sidebar.visibility" = "expand-on-hover";
      };
    };
  };
}

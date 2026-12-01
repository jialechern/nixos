# 当前系统代理后端。
#
# 契约（端口/地址/no_proxy/镜像）在 modules/proxy.nix；本文件只负责后端
# 安装/启动。换后端时只改这里，不动契约；GUI 配置不在 Nix 里。
#
# Clash Verge 默认 Mixed Port 与 proxy.nix 的 httpPort 一致；改 GUI 端口时
# 必须同步 proxy.nix。
{ config, lib, pkgs, ... }:

{
  programs.clash-verge = {
    enable = true;
    package = pkgs.clash-verge-rev;

    # 登录桌面后自启；不是开机 systemd 服务。未登录时 nix-daemon 不保证有代理。
    autoStart = true;

    # TUN 需要 root helper 与 cap_net_admin；tunMode 还会把 checkReversePath
    # 放宽为 loose。这里只授予权限，实际开关仍在 GUI。
    serviceMode = true;
    tunMode = true;
  };

  # 把 TUN fake-IP 段报告给契约，供 pi 等消费者做 SSRF 豁免；实际 DNS 配置仍在 GUI。
  machine.proxy.fakeIpRanges = lib.mkIf config.programs.clash-verge.tunMode [
    "198.18.0.0/15" # Clash Verge 默认 IPv4 fake-IP: 198.18.0.1/16
    "fdfe:dcba:9876::/64" # Clash Verge 默认 IPv6 fake-IP
  ];
}

{
  config,
  lib,
  pkgs,
  ...
}:

{
  # 列出您想要启用的服务:
  # --- ssh ---
  # 启用 OpenSSH 守护进程
  services.openssh.enable = true;

  # --- 防火墙 ---
  # 在防火墙中开放端口
  # networking.firewall.allowedTCPPorts = [ ... ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  # 或者完全禁用防火墙
  # networking.firewall.enable = false;

  # 注: 曾用 networking.firewall.trustedInterfaces = [ "virbr0" ] 放行 libvirt
  # 虚拟网桥, 但那等于放行 guest 直连宿主的所有端口; 没有实测需求, 已删除。
  # 若日后要让 guest 访问宿主上的某个服务, 开那个具体端口, 不要放行整个接口。

  # --- 其它 ---
  # 电源管理
  services.tlp.enable = true;

  # 代理后端见 modules/proxy-backend.nix

  # --- 诊断 ---
  # 系统活动历史: 开服务后 sa1/sa2 才会周期写 /var/log/sa, sar 才能读历史;
  # sar/iostat/pidstat 的 CLI 仍由 modules/software_and_tool.nix 提供。
  services.sysstat.enable = true;

  # debuginfo 服务端: 模块直接引用二进制并设置 DEBUGINFOD_URLS, 无需装进
  # systemPackages (见 modules/software_and_tool.nix 的调试段)。
  services.nixseparatedebuginfod2.enable = true;

  # --- 虚拟机 ---
  # 启用 libvirt 服务
  virtualisation.libvirtd.enable = true;

  # 注: /var/lib/qemu/firmware 由 libvirtd 模块自带的 tmpfiles 规则指向
  # qemu-ovmf-metadata (同一个目标路径后者生效, 实测本仓库这条会被覆盖),
  # 这里不再重复声明

  virtualisation.libvirtd.qemu.vhostUserPackages = with pkgs; [
    virtiofsd # 共享目录更顺手
  ];

  # --- 容器与沙箱 ---
  # Docker/Podman
  virtualisation.podman = {
    enable = true;
    dockerCompat = true; # 将 docker 命令别名指向 podman
  };
  # Flatpak
  services.flatpak.enable = true;
}

# NixOS 系统层 sops-nix 基础设施：导入 NixOS 模块并设置 age 私钥路径。
#
# 与根 sops.nix（Home Manager 层）的选项空间相互独立，但共用同一把 age 私钥
# （~/.config/sops/age/keys.txt）。本层供 root activation 渲染系统服务配置
# （如 modules/proxy-backend.nix 的 mihomo 模板）。
#
# 有意不走 pathExists 可选模块惯例：内部守卫已覆盖 sops-nix input 被注释掉的
# 无代理首装场景；flake.nix 是否保留 sops-nix input 才是本层的总开关。
{ config, lib, options, inputs, username, ... }:

{
  imports = lib.optional (inputs ? sops-nix) inputs.sops-nix.nixosModules.sops;

  config = lib.optionalAttrs (options ? sops) {
    # 路径从 NixOS 用户声明派生，不硬编码；两机都需要该私钥文件。
    sops.age.keyFile = "${config.users.users.${username}.home}/.config/sops/age/keys.txt";
  };
}

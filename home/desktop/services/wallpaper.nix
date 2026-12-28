{ pkgs, ... }:

{
  # --- --- --- 壁纸 --- --- ---
  # awww 由 HM 模块托管 (在 graphical-session.target 之后启动, 且带头
  # ConditionEnvironment=WAYLAND_DISPLAY); 它不认 --cache-dir/--log-level 参数
  services.awww.enable = true;

  # waypaper 是壁纸前端 (niri 的启动项与快捷键调用它)
  # 壁纸目录 ~/Wallpapers 由 home.nix 的 xdg.userDirs.extraConfig.WALLPAPERS
  # 声明并自动创建, 这里不重复声明
  #
  # 临时绕过 nixpkgs 的 waypaper 2.8 打包错误: nixpkgs 把 version 标成了 2.8,
  # 但 src.rev 仍停留在 2026-01-13 的旧快照, 其 __main__.py 里还是 2.7,
  # 会触发 pythonMetadataCheckPhase 的版本不匹配校验. 等 nixpkgs 修复后删除.
  home.packages = [
    (pkgs.waypaper.overrideAttrs {
      postPatch = ''
        substituteInPlace waypaper/__main__.py \
          --replace-fail '__version__ = "2.7"' '__version__ = "2.8"'
      '';
    })
  ];
}

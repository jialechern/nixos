# extension groups 定义 —— 本文件的内容就是 ~/.pi/agent/extension-groups.json
#
# 部署: pi.nix 的 home.file.".pi/agent/extension-groups.json" 用 builtins.toJSON 转成只读
#   软链 (改组请改这里后 rebuild)。
# 消费方: 用户级扩展 extensions-manager.ts 的 /exts 在会话内把这些组装到当前项目的
#   .pi/settings.json:
#     /exts add-group <组>...      装配 (幂等, 已装的跳过)
#     /exts remove-group <组>       卸载该组 (不删组定义)
#     /exts clean                   卸载本项目全部插件 (-y 跳过确认)
#     /exts list                    查看清单 (含组标注; 组名 Tab 补全)
#   装配后扩展自动 reload, 无需重启 pi。写操作要求项目已被信任 (/trust); 未信任时会弹
#   确认, 或加 -y 直接写入; list 始终可用。
# 设计: 这些包不进全局 settings.packages, 未装配它们的项目零启动成本。项目想用不同的组
#   内容时, 可在该项目 .pi/extension-groups.json 定义同名组整体覆盖。
{
  # 基础集合: 通用能力, 任何项目都可能想要
  init = {
    description = "基础集合: 通用能力, 任何项目都可能想要 (待办 / 子代理 / 网页访问)";
    packages = [
      # 待办清单 (MIT, juicesharp): todo 工具 + /todos 命令 + 编辑器上方实时面板
      # 注: 面板折叠键 (ctrl+shift+f) 被 kitty 拦截, 目前实际不可用; 换键说明见 pi.nix。
      "npm:@juicesharp/rpiv-todo"
      # 子代理: 把任务委托给专注的子会话
      "npm:pi-subagents"
      # 网页访问: 搜索 / 抓取 / GitHub 克隆 / PDF / 视频理解
      # 配置见同目录 web-search.nix (部署为 ~/.pi/agent/web-search.json)
      "npm:pi-web-access"
    ];
  };
  # 编码集合: 与基础集合正交, 只含编码相关。add-group 是幂等追加, 各组叠加即得并集:
  # 日常项目只装 init 保持轻量, 编码项目再叠加 coding, 用启动耗时换功能。
  coding = {
    description = "编码集合: 实时代码反馈 LSP 诊断 / linter / autofix (与基础正交)";
    packages = [
      # 实时代码反馈 (LSP 诊断 / linter / autofix)
      "npm:pi-lens"
      # 简单代码审查
      "npm:pi-simplify"
    ];
  };
}

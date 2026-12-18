{
  config,
  lib,
  pkgs,
  ...
}:

# Codex 接入 DeepSeek (默认 deepseek-flash; `codex --profile deepseek-pro` 切到 deepseek-v4-pro)。
#
# 凭据不落 Nix store: model_providers.deepseek.auth 为命令型 bearer token, 运行时
# `cat` sops 解密出的密钥文件, 密钥不进入进程环境, config.toml 里只有文件路径。
#
# 模型目录: vendored 自 DeepSeek 官方 Codex 集成的 models.json (声明上下文窗口、
# 推理档位、图像输入、搜索等元数据), 由 home.file 链到 ~/.codex/models.json。
#
# mutableSettings = true: Codex 运行期会改写 config.toml (项目信任、审批策略等);
# activation 把声明值合并进可写实文件 (mode 600), 未声明键保留, 声明键每次
# activation 重新钉住。profiles 与 models.json 仍是只读 store 软链。
#
# sops.nix 是 pathExists 可选模块; 缺席时 config.sops 不存在, 故上述配置按
# `config ? sops` 条件生成, 此时 Codex 退回默认行为。
{
  programs.codex = {
    enable = true;
    mutableSettings = true;
  } // lib.optionalAttrs (config ? sops) {
    settings = {
      model = "deepseek-flash";
      model_provider = "deepseek";
      model_reasoning_effort = "high";

      # 在 CLI 展示原始思考内容; standalone_web_search 会触发不稳定特性告警,
      # 故关闭告警; 强制 API Key 认证以跳过 ChatGPT 登录。
      show_raw_agent_reasoning = true;
      suppress_unstable_features_warning = true;
      forced_login_method = "api";

      # model_catalog_json 需绝对路径。
      model_catalog_json = "${config.home.homeDirectory}/.codex/models.json";

      features.standalone_web_search = true;

      model_providers.deepseek = {
        name = "deepseek";
        base_url = "https://api.deepseek.com";
        wire_api = "responses";
        supports_standalone_web_search = true;
        auth = {
          command = "${pkgs.coreutils}/bin/cat";
          args = [ "${config.sops.secrets.codex_normal.path}" ];
        };
      };
    };

    # 命名配置档 (codex --profile <name>): 写到 ~/.codex/<name>.config.toml,
    # 叠加在 config.toml 之上, 只需写覆盖项。
    profiles = {
      deepseek-pro = {
        model = "deepseek-v4-pro";
        model_reasoning_effort = "high";
      };
    };
  };

  home.file = lib.mkIf (config ? sops) {
    ".codex/models.json".source = ./codex/models.json;
  };
}

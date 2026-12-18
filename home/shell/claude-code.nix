{
  config,
  lib,
  pkgs,
  ...
}:

# Claude Code 接入 DeepSeek (默认 deepseek-flash[1m]; /model opus 切到 deepseek-v4-pro)。
#
# 凭据不落 Nix store: settings.json 的 apiKeyHelper 在运行时 `cat` sops 解密出的
# 密钥文件 (sops-nix 默认 0400), 输出作为请求凭据发送。
#
# mutableSettings = true: settings.json 是 activation 合并出的可写实文件 (mode 600),
# 这里声明的键每次 activation 覆盖回去, 未声明的键 (permissions / theme / hooks /
# 插件开关等) 由 Claude Code 自己写入并保留。
#
# 有意不设 ANTHROPIC_MODEL / ANTHROPIC_DEFAULT_MODEL: 官方优先级是
# `/model` > `--model` > `ANTHROPIC_MODEL` > settings.model > `ANTHROPIC_DEFAULT_MODEL`,
# 且 `/model` 会把选择写回 settings.model; 若设了环境变量, 保存的切换下次启动即失效。
#
# sops.nix 是 pathExists 可选模块; 缺席时 config.sops 不存在, 故上述配置按
# `config ? sops` 条件生成, 此时退回 Claude Code 原生行为。
{
  programs.claude-code = {
    enable = true;
    mutableSettings = true;

    settings = lib.mkIf (config ? sops) {
      # [1m] 为 Claude Code 的 1M 上下文后缀。
      model = "deepseek-flash[1m]";

      effortLevel = "high";

      apiKeyHelper = "${pkgs.coreutils}/bin/cat '${config.sops.secrets.claude_code_normal.path}'";

      env = {
        ANTHROPIC_BASE_URL = "https://api.deepseek.com/anthropic";

        ANTHROPIC_DEFAULT_SONNET_MODEL = "deepseek-flash[1m]";
        # v4-pro 不支持图片。
        ANTHROPIC_DEFAULT_OPUS_MODEL = "deepseek-v4-pro[1m]";
        ANTHROPIC_DEFAULT_HAIKU_MODEL = "deepseek-flash";
        CLAUDE_CODE_SUBAGENT_MODEL = "deepseek-flash";

        # 自动压缩窗口: 1M 上下文的 75%。
        CLAUDE_CODE_AUTO_COMPACT_WINDOW = "786432";
      };
    };
  };
}

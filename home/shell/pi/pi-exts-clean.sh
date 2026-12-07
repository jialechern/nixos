#!/usr/bin/env bash
# shellcheck shell=bash
#
# pi-exts-clean — 清理项目级/全局插件声明
#
# 用法: pi-exts-clean [-g|--global | -a|--all] [-n|--dry-run] [--keep <source>]...
#
# 默认仅项目级 (<cwd>/.pi/settings.json); -g 仅全局
# ($PI_CODING_AGENT_DIR/settings.json, 默认 ~/.pi/agent/settings.json); -a 两者。
# --keep 指定的源保留 (pi.nix 的 pi-clean wrapper 用它保留 HM 声明的全局包)。
# 只处理 settings 的 packages; 不碰 settings.extensions / 其它配置文件 / pi -e 临时包。

set -o errexit -o nounset -o pipefail

agent_dir=${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}
project_settings=.pi/settings.json

usage() {
  cat <<'EOF'
用法: pi-exts-clean [-g|--global | -a|--all] [-n|--dry-run] [--keep <source>]...

  (无选项)        清理项目级插件 (<cwd>/.pi/settings.json)
  -g, --global    仅清理全局插件 ($PI_CODING_AGENT_DIR/settings.json)
  -a, --all       项目级 + 全局
  -n, --dry-run   只打印将要卸载的源, 不执行
  --keep <source> 保留指定源 (可重复)
  -h, --help      显示本帮助

只处理 settings 的 packages; 不碰 extensions / 其它配置 / pi -e 临时包。
EOF
}

mode=project
dry_run=0
keep=()
while [ "$#" -gt 0 ]; do
  case $1 in
    -g | --global)
      if [ "$mode" = all ]; then
        echo "pi-exts-clean: -g 与 -a 不能同时使用" >&2
        exit 2
      fi
      mode=global
      shift
      ;;
    -a | --all)
      if [ "$mode" = global ]; then
        echo "pi-exts-clean: -g 与 -a 不能同时使用" >&2
        exit 2
      fi
      mode=all
      shift
      ;;
    -n | --dry-run)
      dry_run=1
      shift
      ;;
    --keep)
      if [ "$#" -lt 2 ]; then
        echo "pi-exts-clean: --keep 缺少参数" >&2
        usage >&2
        exit 2
      fi
      keep+=("$2")
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "pi-exts-clean: 未知参数: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case $mode in
  project) scopes=(project) ;;
  global) scopes=(user) ;;
  all) scopes=(project user) ;;
esac

rc=0
removed=0
kept=0
failed=0

for scope in "${scopes[@]}"; do
  if [ "$scope" = project ]; then
    file=$project_settings
    label=项目级
    base=.pi
    remove_args=(remove --local --approve)
  else
    file=$agent_dir/settings.json
    label=全局
    base=$agent_dir
    remove_args=(remove)
  fi

  if [ ! -f "$file" ]; then
    echo "无${label}插件 ($file 不存在)"
    continue
  fi
  if [ ! -w "$file" ]; then
    echo "pi-exts-clean: $file 不可写" >&2
    if [ "$scope" = user ]; then
      echo "  全局 settings.json 由 HM 管理: 需要 mutableSettings = true" >&2
    fi
    failed=$((failed + 1))
    rc=1
    continue
  fi
  if ! jq empty "$file" 2>/dev/null; then
    echo "pi-exts-clean: $file 不是合法 JSON" >&2
    failed=$((failed + 1))
    rc=1
    continue
  fi

  while IFS= read -r src; do
    kept_this=0
    for k in "${keep[@]}"; do
      if [ "$k" = "$src" ]; then
        kept_this=1
        break
      fi
    done
    if [ "$kept_this" -eq 1 ]; then
      echo "保留 $src (HM 声明)"
      kept=$((kept + 1))
      continue
    fi

    # 已存声明里的 local 相对路径按 scope 基目录解析; pi remove 的输入按 cwd 解析,
    # 两者基准不同, 所以这里转成绝对路径再传 (npm:/git:/协议 URL 原样)。
    # case 模式会做 tilde 展开, 所以 "~" 必须加引号才表示字面量 (pi 自己会展开它);
    # SC2088 在此为误报, 故在 case 前禁用。
    # shellcheck disable=SC2088
    case $src in
      npm:* | git:* | http://* | https://* | ssh://*) input=$src ;;
      /* | "~" | "~/"* | file://*) input=$src ;;
      *)
        if ! input=$(realpath -m -- "$base/$src"); then
          echo "pi-exts-clean: 无法解析本地路径: $src" >&2
          failed=$((failed + 1))
          rc=1
          continue
        fi
        ;;
    esac

    if [ "$dry_run" -eq 1 ]; then
      if [ "$input" != "$src" ]; then
        echo "将卸载 $src (输入: $input)"
      else
        echo "将卸载 $src"
      fi
      removed=$((removed + 1))
      continue
    fi

    echo "卸载 $src"
    if pi "${remove_args[@]}" "$input"; then
      removed=$((removed + 1))
    else
      failed=$((failed + 1))
      rc=1
    fi
  done < <(jq -r '.packages[]? | if type == "object" then .source else . end' "$file")
done

if [ "$dry_run" -eq 1 ]; then
  echo "完成: 将卸载 $removed / 保留 $kept / 失败 $failed"
else
  echo "完成: 卸载 $removed / 保留 $kept / 失败 $failed"
  if [ "$removed" -gt 0 ]; then
    echo "提示: 若仍有 pi 会话在运行, 执行 /reload 或重启后生效"
  fi
fi
exit "$rc"

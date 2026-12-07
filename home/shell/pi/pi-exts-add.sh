#!/usr/bin/env bash
# shellcheck shell=bash
#
# pi-exts-add — 把给定插件源装配到当前项目的 .pi/settings.json (幂等)
#
# 用法: pi-exts-add <source>...
#
# 由 pi.nix 的 pi-init / pi-coding wrapper 以组列表调用, 不进 PATH。
# 只处理项目级 (<cwd>/.pi/settings.json):
#   - 已声明的源跳过; 按 pi 的包身份比较 (npm 按包名; git 按仓库 URL, 不含 ref),
#     因此项目里手动钉的版本 / tag / commit 不会被改写;
#   - 其余执行 pi install --local --approve <source>。
# 其它形式 (local 等) 按字面串比较。--approve 只作用于本命令进程, 不保存项目信任决定。

set -o errexit -o nounset -o pipefail

settings=.pi/settings.json

usage() {
  cat <<'EOF'
用法: pi-exts-add <source>...

把插件源装配到当前项目的 .pi/settings.json (幂等):
  - 已声明的源跳过 (npm 按包名、git 按仓库 URL 比较, 不改写已钉版本/ref)
  - 其余执行 pi install --local --approve <source>

由 pi-init / pi-coding 调用; 额外参数视为额外要装的源。
EOF
}

# 包身份 (对齐 pi getPackageIdentity 的近似):
#   npm:name@ver        -> name
#   git:... / 协议 URL  -> git:host/path (去 ref / 凭据 / 端口 / .git / 尾部斜杠;
#                          github.com 的 /tree/ 折叠到仓库根)
#   其它 (local / git@host:path / github:... 等) -> 字面串 (后两者 pi 也视为 local)
# 少数 hosted-git-info 形态 (如非 github 的 /tree/、owner/repo 简写) 可能归一不到一起;
# 解析失败时退回字面串 —— 最坏是多装一次并改写声明, 不会误跳过。
package_identity() {
  jq -rn --arg s "$1" '
    $s as $orig
    | try (
        if ($orig | startswith("npm:")) then
          ($orig | ltrimstr("npm:") | capture("^(?<n>@?[^@]+(?:/[^@]+)?)(?:@.+)?$").n)
        elif (($orig | startswith("git:")) or ($orig | test("^(https?|ssh)://"))) then
          ($orig
           | (if startswith("git://") then . else ltrimstr("git:") end)
           | if test("^(https?|ssh|git)://") then
               capture("^(?:https?|ssh|git)://(?:[^@/]+@)?(?<host>[^/:]+)(?::[0-9]+)?/+(?<path>[^@#?]+)(?:[@#].+)?$")
             else
               capture("^(?<host>[^/:]+)/(?<path>[^@#]+)(?:[@#].+)?$")
             end
           | (if .host == "github.com"
              then .path |= sub("^(?<repo>[^/]+/[^/]+)/tree(?:/.*)?$"; "\(.repo)")
              else . end)
           | .path |= (sub("/+$"; "") | sub("\\.git$"; ""))
           | "git:\(.host)/\(.path)")
        else $orig end
      ) catch $orig
  '
}

want=()
for arg in "$@"; do
  case $arg in
    -h | --help)
      usage
      exit 0
      ;;
    -*)
      echo "pi-exts-add: 未知选项: $arg" >&2
      usage >&2
      exit 2
      ;;
    *) want+=("$arg") ;;
  esac
done

if [ "${#want[@]}" -eq 0 ]; then
  usage >&2
  exit 2
fi

# 已声明集合 (身份规则见 package_identity)
have=()
if [ -f "$settings" ]; then
  if ! jq empty "$settings" 2>/dev/null; then
    echo "pi-exts-add: $settings 不是合法 JSON" >&2
    exit 1
  fi
  while IFS= read -r src; do
    have+=("$(package_identity "$src")")
  done < <(jq -r '.packages[]? | if type == "object" then .source else . end' "$settings")
fi

installed=0
skipped=0
failed=0
rc=0

for src in "${want[@]}"; do
  id=$(package_identity "$src")
  seen=0
  for h in "${have[@]}"; do
    if [ "$h" = "$id" ]; then
      seen=1
      break
    fi
  done

  if [ "$seen" -eq 1 ]; then
    echo "跳过 $src (已声明)"
    skipped=$((skipped + 1))
  elif pi install --local --approve "$src"; then
    installed=$((installed + 1))
  else
    echo "pi-exts-add: 安装失败: $src" >&2
    failed=$((failed + 1))
    rc=1
  fi
done

echo "完成: 安装 $installed / 跳过 $skipped / 失败 $failed"
exit "$rc"

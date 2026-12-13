#!/bin/bash
# 清理 GitHub 上的残留 draft release（build-* / esp32c3-build-*）
#
# 用法:
#   GH_TOKEN=ghp_xxxx bash tools/clean-releases.sh        # 先看会删什么
#   GH_TOKEN=ghp_xxxx bash tools/clean-releases.sh --yes  # 真删
#
# token 需要 Contents: Read and write（Fine-grained，只选本仓库即可）
set -uo pipefail
REPO="${GH_REPO:-kicer/esp32-mg4}"
API="https://api.github.com/repos/$REPO"

[ -z "${GH_TOKEN:-}" ] && { echo "缺 GH_TOKEN"; exit 1; }

echo "== 列出所有 release（含 draft）=="
JSON=$(curl -s -H "Authorization: Bearer $GH_TOKEN" \
             -H "Accept: application/vnd.github+json" \
             "$API/releases?per_page=100")
echo "$JSON" | python3 -c "
import sys, json
d = json.load(sys.stdin)
if isinstance(d, dict):
    print('API 返回错误:', d.get('message')); sys.exit(1)
print(f'共 {len(d)} 个')
for r in d:
    print(f\"  id={r['id']:<12} {r['tag_name']:<22} draft={r['draft']:<5} assets={len(r.get('assets',[]))}\")
" || exit 1

# 删除规则：draft 且 tag 以 build- 或 esp32c3-build- 开头
TARGETS=$(echo "$JSON" | python3 -c "
import sys, json
for r in json.load(sys.stdin):
    t = r['tag_name']
    if r['draft'] and (t.startswith('build-') or t.startswith('esp32c3-build-')):
        print(r['id'], t)
")

if [ -z "$TARGETS" ]; then
    echo
    echo "没有匹配的 draft release，无需清理"
    exit 0
fi

echo
echo "== 待删除 =="
echo "$TARGETS" | while read -r id tag; do echo "  $tag (id=$id)"; done
echo

if [ "${1:-}" != "--yes" ]; then
    echo "这是预演。确认无误后加 --yes 真删："
    echo "  GH_TOKEN=... bash $0 --yes"
    exit 0
fi

echo "== 开始删除 =="
echo "$TARGETS" | while read -r id tag; do
    code=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE \
        -H "Authorization: Bearer $GH_TOKEN" \
        -H "Accept: application/vnd.github+json" \
        "$API/releases/$id")
    case "$code" in
        204) echo "  ✓ $tag" ;;
        *)   echo "  ✗ $tag  HTTP $code" ;;
    esac
done

echo
echo "完成。tag 本身不会被删，如需清理："
echo "  git push origin --delete <tag>"

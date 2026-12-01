#!/bin/bash
set -euo pipefail

[[ $# -le 1 ]] || { printf '使い方: scan.sh [案件ディレクトリ]\n' >&2; exit 2; }
root=$(cd -- "${1:-.}" && pwd -P)
targets=()
for name in memory skills; do
  if [[ -d $root/$name ]]; then
    targets+=("$root/$name")
  else
    printf '対象なし: %s\n' "$name"
  fi
done
if [[ ! -d $root/memory && ! -d $root/skills ]]; then exit 0; fi

now=$(date +%s)
# 本文を表示せず、重複した行番号だけを示す。
find "${targets[@]}" -type f -name '*.md' -print0 |
  while IFS= read -r -d '' file; do
    lines=$(awk 'END { print NR }' "$file")
    modified=$(stat -c '%Y' "$file" 2>/dev/null || stat -f '%m' "$file")
    day=$(date -d "@$modified" +%F 2>/dev/null || date -r "$modified" +%F)
    printf '%s | %s行 | 更新日 %s\n' "${file#"$root"/}" "$lines" "$day"
    if (( lines > 200 )); then printf '  長さを確認（200行超）\n'; fi
    if (( now - modified >= 90 * 86400 )); then printf '  内容の古さを確認（更新から90日以上）\n'; fi
    awk '
      /^[[:space:]]*$/ || /^---$/ { next }
      /^#+[[:space:]]+/ {
        heading = $0
        sub(/^#+[[:space:]]+/, "", heading)
        sub(/[[:space:]]+$/, "", heading)
        if (heading in headings) printf "  見出し重複: %d行・%d行\n", headings[heading], NR
        else headings[heading] = NR
      }
      {
        if ($0 in lines) printf "  同一行: %d行・%d行\n", lines[$0], NR
        else lines[$0] = NR
      }
    ' "$file"
  done

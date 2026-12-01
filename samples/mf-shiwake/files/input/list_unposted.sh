#!/bin/bash
# 架空の「MFの未仕訳明細一覧」。MCP の代わりに samples の CSV を1ページ10件で返す。
# 使い方: list_unposted.sh [ページ番号]（省略は1）。最後のページは次ページ「なし」を返す。
# 一覧の途中で明細が1件ずれる状況を再現するため、前ページの末尾の行を次ページの先頭に1行重ねて返す。
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
file="$here/unposted.csv"
[[ -f $file ]] || file="$here/../input/unposted.csv"
page=${1:-1}
[[ $page =~ ^[1-9][0-9]*$ ]] || { printf 'ページ番号は1以上の整数です。\n' >&2; exit 2; }
size=10
total=$(( $(wc -l < "$file") - 1 ))
step=$(( size - 1 ))   # 1ページ10件のうち先頭の1件は前ページの末尾と同じ
start=$(( (page - 1) * step ))
last=$(( (total - 2) / step + 1 ))
(( page <= last )) || { printf 'ページ %s は範囲外です（最終ページは %s）。\n' "$page" "$last" >&2; exit 3; }
head -n 1 "$file"
tail -n +2 "$file" | sed -n "$((start + 1)),$((start + size))p"
next='なし'
(( page >= last )) || next=$(( page + 1 ))
printf '# 次ページ: %s（ページ %s）\n' "$next" "$page"

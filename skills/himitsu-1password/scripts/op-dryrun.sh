#!/bin/bash
# shellcheck disable=SC2016
# .env.op を実行せずに点検する。op の有無・サインイン状態・参照の形・実値の直書きを調べ、
# 「どう渡すか」を表示する。値は読まない・表示しない（op read/op run/op inject は呼ばない）。
set -euo pipefail

[[ $# -eq 1 && -f $1 ]] || { printf '使い方: op-dryrun.sh <.env.op のパス>\n' >&2; exit 2; }
file=$1
ok=0; bad=0; raw=0
printf '点検対象: %s\n' "$file"
while IFS= read -r line || [[ -n $line ]]; do
  [[ -z ${line//[[:space:]]/} || $line == \#* ]] && continue
  if [[ $line != *=* ]]; then printf '  ? 形式不明の行（名前=参照 の形ではない）\n'; bad=$((bad + 1)); continue; fi
  name=${line%%=*}
  ref=${line#*=}
  if [[ $ref =~ ^op://[^/]+/[^/]+/[^/]+$ ]]; then
    printf '  OK  %s -> 参照の形式は正しい\n' "$name"; ok=$((ok + 1))
  elif [[ $ref == op://* ]]; then
    printf '  NG  %s -> 参照の形式が違う（op://保管庫/項目/フィールド の3つが必要）\n' "$name"; bad=$((bad + 1))
  else
    printf '  危険 %s -> 実値が直接書かれている（値は表示しない）。op:// の参照に置き換え、値は保管庫へ移して作り直す\n' "$name"; raw=$((raw + 1))
  fi
done < "$file"
printf '結果: 正しい参照 %s件、形式の誤り %s件、実値の直書き %s件\n' "$ok" "$bad" "$raw"

if ! command -v op >/dev/null 2>&1; then
  printf 'op: 未導入。Mac は `brew install 1password-cli`、WSL は `bash install/install.sh` で入れ、1Passwordアプリの設定でCLI連携を有効にする。\n'
elif op whoami >/dev/null 2>&1; then
  printf 'op: サインイン済み。\n'
else
  printf 'op: 導入済みだが未サインイン。人が操作する端末は1PasswordアプリのCLI連携（または `op signin`）、無人実行はサービスアカウントの OP_SERVICE_ACCOUNT_TOKEN を人が渡す。\n'
fi
printf '渡し方: op run --env-file=%s -- <キーが必要なコマンド>\n' "$file"
printf '  （参照が実値に置き換わるのは、そのコマンドの実行中の環境変数の中だけ。このスクリプトは実行しない）\n'
(( bad == 0 && raw == 0 )) || exit 1

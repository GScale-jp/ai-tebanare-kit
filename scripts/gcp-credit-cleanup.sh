#!/bin/bash
# gcp-credit-setup.sh が作ったプロジェクトを止める。
# 予算アラートを消し、請求先を外し、確認のうえプロジェクトを削除する。--dry-run なら表示だけで何も実行しない。
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
record="$root/work/gcp-project.txt"
dry=false
yes=false

usage() {
  printf '使い方: gcp-credit-cleanup.sh [--dry-run] [--yes]\n' >&2
  exit 2
}
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry=true ;;
    --yes) yes=true ;;
    -h|--help) usage ;;
    *) usage ;;
  esac
done

die() { printf '失敗: %s\n' "$*" >&2; exit 1; }
run() {
  printf '+ %s\n' "$*"
  "$dry" && return 0
  "$@"
}

[[ -f $record ]] || die 'work/gcp-project.txt がありません。片付ける対象が分かりません。'
project=$(sed -n 's/^project=//p' "$record" | head -n 1)
created=$(sed -n 's/^created=//p' "$record" | head -n 1)
billing=$(sed -n 's/^billing=//p' "$record" | head -n 1)
budget=$(sed -n 's/^budget=//p' "$record" | head -n 1)
[[ $project =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]$ ]] || die 'work/gcp-project.txt のプロジェクトIDが正しくありません。'
if [[ $created != yes ]]; then
  die "プロジェクト $project は既存のものを使ったので、このスクリプトでは消しません。必要なら Google Cloud の画面から自分で止めてください。"
fi
command -v gcloud >/dev/null 2>&1 || { "$dry" || die 'gcloud が見つかりません。'; }

printf '片付けるプロジェクト: %s\n' "$project"
if ! "$yes" && ! "$dry"; then
  printf '予算アラートを消し、このプロジェクトの請求先を外して削除します。元に戻せるのは30日以内だけです。よろしいですか [y/N] ' >&2
  read -r answer || exit 1
  [[ $answer == y || $answer == Y ]] || die '中止しました。'
fi

# 予算アラート。記録が無いときは、表示名 tebanare-<プロジェクトID> で探す。
if [[ -z $budget && -n $billing && $billing =~ ^[0-9A-F]{6}-[0-9A-F]{6}-[0-9A-F]{6}$ ]] && ! "$dry"; then
  budget=$(gcloud billing budgets list --billing-account="$billing" \
    --filter="displayName=tebanare-$project" --format='value(name)' 2>/dev/null | head -n 1 || true)
fi
if [[ -n $budget && -n $billing ]]; then
  run gcloud billing budgets delete "${budget##*/}" --billing-account="$billing" --quiet ||
    printf '警告: 予算アラートを消せませんでした。請求先の画面（console.cloud.google.com/billing）の「予算とアラート」から消してください。\n' >&2
else
  printf '予算アラートの記録がないので、予算の削除は飛ばします。\n'
fi
run gcloud billing projects unlink "$project" || printf '警告: 請求先を外せませんでした（すでに外れている可能性があります）。続けます。\n' >&2
run gcloud projects delete "$project" --quiet
if ! "$dry"; then
  rm -f "$record"
  printf '削除しました。work/gcp-project.txt も消しました。\n'
fi

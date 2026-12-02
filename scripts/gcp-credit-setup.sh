#!/bin/bash
# Google Cloud クレジット用の準備スクリプト。
# プロジェクト作成 → 請求先をつなぐ → Vertex AI を有効化 → 予算アラート → Gemini を1回呼ぶ。
# 課金に関わる操作は、実行前に必ず確認します（--yes で省略）。--dry-run なら表示だけで何も実行しません。
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
record="$root/work/gcp-project.txt"
model=${TEBANARE_GEMINI_MODEL:-gemini-3.8-flash}
location=global
budget_usd=5

project=
billing=
dry=false
yes=false
skip_billing=false
skip_budget=false
skip_enable=false

usage() {
  cat >&2 <<'USAGE'
使い方: gcp-credit-setup.sh [オプション]
  --project <ID>    既存のプロジェクトを使う（省略すると tebanare-<6桁> を新規作成）
  --billing <ID>    請求先アカウントID（省略すると一覧から選ぶ）
  --model <名前>    呼ぶ Gemini のモデル名（既定: gemini-3.8-flash。環境変数 TEBANARE_GEMINI_MODEL でも可）
  --dry-run         実行するコマンドを表示するだけで、何も実行しない
  --yes             確認の質問を省略する
  --skip-billing    請求先をつなぐ手順を飛ばす
  --skip-budget     予算アラートを作る手順を飛ばす
  --skip-enable     API の有効化を飛ばす
USAGE
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) [[ $# -ge 2 ]] || usage; project=$2; shift 2 ;;
    --billing) [[ $# -ge 2 ]] || usage; billing=$2; shift 2 ;;
    --model) [[ $# -ge 2 ]] || usage; model=$2; shift 2 ;;
    --dry-run) dry=true; shift ;;
    --yes) yes=true; shift ;;
    --skip-billing) skip_billing=true; shift ;;
    --skip-budget) skip_budget=true; shift ;;
    --skip-enable) skip_enable=true; shift ;;
    -h|--help) usage ;;
    *) printf '知らないオプションです: %s\n' "$1" >&2; usage ;;
  esac
done

say() { printf '%s\n' "$*"; }
warn() { printf '警告: %s\n' "$*" >&2; }
die() { printf '失敗: %s\n' "$*" >&2; exit 1; }

# 実行するコマンドを表示し、--dry-run でなければ実行する。
run() {
  printf '+ %s\n' "$*"
  "$dry" && return 0
  "$@"
}

confirm() {
  "$yes" && return 0
  "$dry" && return 0
  local answer
  printf '%s [y/N] ' "$1" >&2
  read -r answer || return 1
  [[ $answer == y || $answer == Y ]]
}

# --- 1. gcloud の確認 ---
if ! command -v gcloud >/dev/null 2>&1; then
  cat >&2 <<'MSG'
gcloud（Google Cloud CLI）が見つかりません。次のどちらかで入れてから、もう一度実行してください。
  Mac:            brew install --cask gcloud-cli
  Ubuntu（WSL2）: docs/google-cloud-credit.md の「gcloud を入れる」の手順
  公式の手順:     https://cloud.google.com/sdk/docs/install
MSG
  "$dry" || exit 1
  warn '--dry-run のため、このまま流れだけ表示します。'
fi

# --- 2. ログインの確認 ---
if ! "$dry"; then
  account=$(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>/dev/null | head -n 1 || true)
  [[ -n $account ]] || die 'gcloud にログインしていません。先に「gcloud auth login」を実行してください。'
  say "ログイン中のアカウント: $account"
  if ! gcloud auth application-default print-access-token >/dev/null 2>&1; then
    warn 'ADC（アプリ用のログイン）が未設定です。スキルから Vertex AI を使う前に「gcloud auth application-default login」を実行してください。'
  fi
else
  say '+ gcloud auth list（ログイン確認）'
  say '+ gcloud auth application-default print-access-token（ADC 確認）'
fi

# --- 3. プロジェクト ---
created=no
if [[ -z $project ]]; then
  suffix=$(printf '%06d' $(( (RANDOM * 32768 + RANDOM) % 1000000 )))
  project="tebanare-$suffix"
  created=yes
  say "新しいプロジェクトを作ります: $project"
  confirm "プロジェクト $project を作ります。よろしいですか" || die '中止しました。'
  run gcloud projects create "$project" --name="tebanare-kit"
else
  say "既存のプロジェクトを使います: $project"
  if ! "$dry"; then
    gcloud projects describe "$project" --format='value(projectId)' >/dev/null 2>&1 ||
      die "プロジェクト $project が見つからないか、権限がありません。"
  fi
fi

# 片付け用の記録（work/ は .gitignore 済み）。cleanup は created=yes のものだけ削除する。
if ! "$dry"; then
  mkdir -p "$root/work"
  printf 'project=%s\ncreated=%s\n' "$project" "$created" > "$record"
  say "記録しました: work/gcp-project.txt"
else
  say "+ work/gcp-project.txt に project=$project created=$created を書く"
fi

# --- 4. 請求先 ---
if "$skip_billing"; then
  say '請求先をつなぐ手順は飛ばします。'
else
  if [[ -z $billing ]]; then
    if "$dry"; then
      billing='<請求先ID>'
      say '+ gcloud billing accounts list --filter=open=true（一覧から選ぶ）'
    else
      ids=()
      names=()
      while IFS=$'\t' read -r id name; do
        [[ -n $id ]] || continue
        ids+=("$id")
        names+=("$name")
      done < <(gcloud billing accounts list --filter=open=true --format='value(name.basename(),displayName)' 2>/dev/null || true)
      count=${#ids[@]}
      if [[ $count -eq 0 ]]; then
        die '使える請求先アカウントがありません。クレジットの受け取りと、console.cloud.google.com/billing での反映を確かめてください（docs/google-cloud-credit.md の「詰まったとき」）。'
      elif [[ $count -eq 1 ]]; then
        billing=${ids[0]}
        say "請求先アカウントは1つです: ${names[0]}（$billing）"
      else
        say '請求先アカウントを選んでください。'
        i=0
        while [[ $i -lt $count ]]; do
          printf '  %d) %s（%s）\n' $((i + 1)) "${names[$i]}" "${ids[$i]}"
          i=$((i + 1))
        done
        printf '番号: ' >&2
        read -r pick || die '中止しました。'
        [[ $pick =~ ^[0-9]+$ && $pick -ge 1 && $pick -le $count ]] || die '番号が正しくありません。'
        billing=${ids[$((pick - 1))]}
      fi
    fi
  fi
  confirm "請求先 $billing をプロジェクト $project につなぎます。課金の対象になります。よろしいですか" || die '中止しました。'
  run gcloud billing projects link "$project" --billing-account="$billing"
fi

# --- 5. API の有効化 ---
if "$skip_enable"; then
  say 'API の有効化は飛ばします。'
else
  run gcloud services enable aiplatform.googleapis.com --project="$project"
fi

# --- 6. 予算アラート ---
if "$skip_budget"; then
  say '予算アラートは飛ばします。'
elif "$skip_billing" && [[ -z $billing ]]; then
  warn '請求先が分からないため、予算アラートは作りません（--billing を付けると作れます）。'
else
  if "$dry"; then
    number='<プロジェクト番号>'
  else
    number=$(gcloud projects describe "$project" --format='value(projectNumber)' 2>/dev/null || true)
  fi
  budget_ok=true
  if [[ -z $number ]]; then
    budget_ok=false
  else
    run gcloud services enable billingbudgets.googleapis.com --project="$project" || budget_ok=false
    if "$budget_ok"; then
      run gcloud billing budgets create \
        --billing-account="$billing" \
        --display-name="tebanare-$project" \
        --budget-amount="${budget_usd}USD" \
        --filter-projects="projects/$number" \
        --threshold-rule=percent=0.5 \
        --threshold-rule=percent=0.9 \
        --threshold-rule=percent=1.0 || budget_ok=false
    fi
  fi
  if ! "$budget_ok"; then
    warn '予算アラートを作れませんでした。続けますが、請求先の画面（console.cloud.google.com/billing）で使用額をときどき確認してください。'
  fi
fi

# --- 7. Gemini を1回呼ぶ ---
say "Gemini を1回呼びます（モデル: ${model}・ロケーション: ${location}）。"
endpoint="https://aiplatform.googleapis.com/v1/projects/$project/locations/$location/publishers/google/models/${model}:generateContent"
body='{"contents":[{"role":"user","parts":[{"text":"「接続できました」とだけ日本語で返してください。"}]}]}'
if "$dry"; then
  say "+ curl -X POST -H \"Authorization: Bearer \$(gcloud auth print-access-token)\" $endpoint -d '...'"
else
  token=$(gcloud auth print-access-token) || die 'アクセストークンを取れませんでした。「gcloud auth login」をやり直してください。'
  response=$(mktemp)
  trap 'rm -f "$response"' EXIT
  status=$(curl -sS -m 90 -o "$response" -w '%{http_code}' -X POST \
    -H "Authorization: Bearer $token" -H 'Content-Type: application/json' \
    "$endpoint" -d "$body") || status=000
  if [[ $status == 200 ]]; then
    reply=$(grep -m 1 '"text"' "$response" | sed -e 's/^[[:space:]]*"text": *"//' -e 's/",\{0,1\}$//' || true)
    say "Gemini の返事: ${reply:-（本文を取り出せませんでした）}"
  else
    printf '失敗: Gemini の呼び出しが HTTP %s でした。\n' "$status" >&2
    grep -m 3 -E '"(message|status)"' "$response" >&2 || true
    die 'docs/google-cloud-credit.md の「詰まったとき」の表を見てください。'
  fi
fi

# --- 8. 使い方 ---
cat <<EOF

準備ができました。プロジェクト: $project
スキルから Vertex AI を使うときは、次の環境変数を付けます。
  export GOOGLE_CLOUD_PROJECT=$project
  export GOOGLE_CLOUD_LOCATION=$location
終わったら、止めるために次を実行してください。
  bash scripts/gcp-credit-cleanup.sh
EOF

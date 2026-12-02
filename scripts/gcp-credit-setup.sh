#!/bin/bash
# Google Cloud クレジット用の準備スクリプト。
# 引数なしで動きます。聞かれるのは「この請求先でよいですか (Y/n)」の1回だけです。
# 流れ: 請求先を選ぶ → 確認1回 → プロジェクト作成 → 請求先をつなぐ → Vertex AI を有効化 → 予算アラート → Gemini を1回呼ぶ。
# --yes で確認も省略します。--dry-run なら表示だけで何も実行しません。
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
使い方: gcp-credit-setup.sh [オプション]   （オプションなしでも動きます）
  --yes             確認の質問も省略する（AI から呼ぶとき、先に人へ確認してから付ける）
  --billing <ID>    請求先アカウントID（省略すると、開いている請求先から選ぶ）
  --project <ID>    既存のプロジェクトを使う（省略すると tebanare-<6桁> を新規作成）
  --model <名前>    呼ぶ Gemini のモデル名（既定: gemini-3.8-flash。環境変数 TEBANARE_GEMINI_MODEL でも可）
  --dry-run         実行するコマンドを表示するだけで、何も実行しない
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

# 失敗したときだけ案内を足して実行する（set -e でも案内が出る）。
run_hint() {
  local hint=$1; shift
  run "$@" || { printf '案内: %s\n' "$hint" >&2; return 1; }
}

# 既定は「はい」。Enter だけでも進む。
confirm() {
  "$yes" && return 0
  "$dry" && return 0
  [[ -t 0 ]] || die '確認の入力を受け取れません。人に確認したうえで --yes を付けて実行してください。'
  local answer
  printf '%s [Y/n] ' "$1" >&2
  read -r answer || return 1
  [[ -z $answer || $answer == y || $answer == Y ]]
}

# --- 1. gcloud の確認 ---
# 公式のインストーラーは ~/google-cloud-sdk に入る。PATH に無くても見つける。
if ! command -v gcloud >/dev/null 2>&1 && [[ -x $HOME/google-cloud-sdk/bin/gcloud ]]; then
  PATH="$HOME/google-cloud-sdk/bin:$PATH"
fi
if ! command -v gcloud >/dev/null 2>&1; then
  cat >&2 <<'MSG'
gcloud（Google Cloud CLI）が見つかりません。次のどちらかで入れてから、もう一度実行してください。
  Mac:            brew install --cask gcloud-cli
  Ubuntu（WSL2）: curl -sSL https://sdk.cloud.google.com | bash -s -- --disable-prompts
                  （管理者権限は要りません。終わったら ターミナルを開き直すか source ~/google-cloud-sdk/path.bash.inc）
  公式の手順:     https://cloud.google.com/sdk/docs/install
MSG
  "$dry" || exit 1
  warn '--dry-run のため、このまま流れだけ表示します。'
fi

# --- 2. ログインの確認 ---
if ! "$dry"; then
  account=$(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>/dev/null | head -n 1 || true)
  if [[ -z $account ]]; then
    [[ -t 0 ]] || die 'gcloud にログインしていません。先に「gcloud auth login」を実行してください（ブラウザが開きます）。'
    say 'gcloud にログインしていません。ブラウザが開くので、クレジットを受け取った Google アカウントでログインしてください。'
    gcloud auth login
    account=$(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>/dev/null | head -n 1 || true)
    [[ -n $account ]] || die 'ログインを確認できませんでした。'
  fi
  say 'gcloud にログインしています。'
  if ! gcloud auth application-default print-access-token >/dev/null 2>&1; then
    warn 'ADC（アプリ用のログイン）が未設定です。スキルから Vertex AI を使う前に「gcloud auth application-default login」を実行してください。'
  fi
else
  say '+ gcloud auth list（ログイン確認。未ログインなら gcloud auth login）'
fi

# --- 3. 請求先を選ぶ（確認の前に決めておく） ---
billing_name=
if "$skip_billing"; then
  say '請求先をつなぐ手順は飛ばします。'
elif [[ -z $billing ]]; then
  if "$dry"; then
    billing='<請求先ID>'
    billing_name='<請求先の名前>'
    say '+ gcloud billing accounts list --filter=open=true（開いている請求先から選ぶ）'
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
      die '開いている請求先アカウントがありません。会場で配られたリンクからクレジットを受け取ったか、console.cloud.google.com/billing に請求先が出ているかを確かめてください（docs/google-cloud-credit.md の「詰まったとき」）。'
    elif [[ $count -eq 1 ]]; then
      billing=${ids[0]}
      billing_name=${names[0]}
    else
      say '開いている請求先アカウントが複数あります。クレジットを受け取った請求先を選んでください。'
      i=0
      while [[ $i -lt $count ]]; do
        printf '  %d) %s\n' $((i + 1)) "${names[$i]}"
        i=$((i + 1))
      done
      [[ -t 0 ]] || die '選ぶ入力を受け取れません。請求先を人に選んでもらい、--billing <ID> を付けて実行してください。'
      printf '番号: ' >&2
      read -r pick || die '中止しました。'
      [[ $pick =~ ^[0-9]+$ && $pick -ge 1 && $pick -le $count ]] || die '番号が正しくありません。'
      billing=${ids[$((pick - 1))]}
      billing_name=${names[$((pick - 1))]}
    fi
  fi
else
  billing_name=$billing
  if ! "$dry"; then
    billing_name=$(gcloud billing accounts describe "$billing" --format='value(displayName)' 2>/dev/null || true)
    [[ -n $billing_name ]] || billing_name=$billing
  fi
fi

# --- 4. 確認（ここだけ） ---
created=no
if [[ -z $project ]]; then
  suffix=$(printf '%06d' $(( (RANDOM * 32768 + RANDOM) % 1000000 )))
  project="tebanare-$suffix"
  created=yes
  plan="新しいプロジェクト $project を作り、"
else
  plan="既存のプロジェクト $project を、"
fi
if "$skip_billing"; then
  plan="${plan}請求先はつながずに進めます。"
else
  plan="${plan}請求先「${billing_name}」につなぎます（そのプロジェクトで使った分が請求先から引かれます）。"
fi
say "$plan"
say "Vertex AI を有効にし、\$${budget_usd} 相当の予算アラートを付けて、Gemini を1回呼びます。"
confirm 'この請求先でよいですか' || die '中止しました。'

# --- 5. プロジェクト ---
if [[ $created == yes ]]; then
  run_hint 'プロジェクトの作成か請求先へのつなぎに失敗した場合、会社の Google Workspace のアカウントで管理者の設定により止められていることがあるので、個人の Gmail アカウントで gcloud auth login からやり直してください。' gcloud projects create "$project" --name="tebanare-kit"
else
  if ! "$dry"; then
    gcloud projects describe "$project" --format='value(projectId)' >/dev/null 2>&1 ||
      die "プロジェクト $project が見つからないか、権限がありません。"
  fi
fi

# 片付け用の記録（work/ は .gitignore 済み）。cleanup は created=yes のものだけ削除する。
write_record() {
  "$dry" && return 0
  mkdir -p "$root/work"
  printf 'project=%s\ncreated=%s\nbilling=%s\nbudget=%s\n' "$project" "$created" "$billing" "${budget_name:-}" > "$record"
}
budget_name=
if ! "$dry"; then
  write_record
  say '記録しました: work/gcp-project.txt'
else
  say "+ work/gcp-project.txt に project=$project created=$created を書く"
fi

# --- 6. 請求先をつなぐ ---
if ! "$skip_billing"; then
  run_hint 'プロジェクトの作成か請求先へのつなぎに失敗した場合、会社の Google Workspace のアカウントで管理者の設定により止められていることがあるので、個人の Gmail アカウントで gcloud auth login からやり直してください。' gcloud billing projects link "$project" --billing-account="$billing"
fi

# --- 7. API の有効化 ---
if "$skip_enable"; then
  say 'API の有効化は飛ばします。'
else
  run gcloud services enable aiplatform.googleapis.com --project="$project"
fi

# --- 8. 予算アラート ---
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
  # 予算の通貨は請求先の通貨に合わせる必要がある（合わないと INVALID_ARGUMENT になる）。
  budget_amount="${budget_usd}USD"
  if ! "$dry"; then
    currency=$(gcloud billing accounts describe "$billing" --format='value(currencyCode)' 2>/dev/null || true)
    case "$currency" in
      JPY) budget_amount="800JPY" ;;   # おおよそ $5
      ''|USD) ;;
      *) warn "請求先の通貨は ${currency} です。予算アラートは ${budget_usd}USD で試します（失敗したら警告だけ出して続けます）。" ;;
    esac
  fi
  budget_ok=true
  if [[ -z $number ]]; then
    budget_ok=false
  else
    run gcloud services enable billingbudgets.googleapis.com --project="$project" || budget_ok=false
    if "$budget_ok"; then
      # --format=value(name) で作った予算の名前を受け取り、片付けで消せるように記録する。
      if "$dry"; then
        run gcloud billing budgets create --billing-account="$billing" --display-name="tebanare-$project" \
          --budget-amount="$budget_amount" --filter-projects="projects/$number" \
          --threshold-rule=percent=0.5 --threshold-rule=percent=0.9 --threshold-rule=percent=1.0
      else
        printf '+ gcloud billing budgets create ...（%s の予算アラート）\n' "tebanare-$project"
        budget_name=$(gcloud billing budgets create \
          --billing-account="$billing" \
          --display-name="tebanare-$project" \
          --budget-amount="$budget_amount" \
          --filter-projects="projects/$number" \
          --threshold-rule=percent=0.5 \
          --threshold-rule=percent=0.9 \
          --threshold-rule=percent=1.0 \
          --format='value(name)') || budget_ok=false
        [[ -z $budget_name ]] || write_record
      fi
    fi
  fi
  if ! "$budget_ok"; then
    warn '予算アラートを作れませんでした。続けますが、請求先の画面（console.cloud.google.com/billing）で使用額をときどき確認してください。'
  fi
fi

# --- 9. Gemini を1回呼ぶ ---
say "Gemini を1回呼びます（モデル: ${model}・ロケーション: ${location}）。"
endpoint="https://aiplatform.googleapis.com/v1/projects/$project/locations/$location/publishers/google/models/${model}:generateContent"
body='{"contents":[{"role":"user","parts":[{"text":"「接続できました」とだけ日本語で返してください。"}]}]}'
if "$dry"; then
  say "+ curl -X POST -H \"Authorization: Bearer \$(gcloud auth print-access-token)\" $endpoint -d '...'"
else
  token=$(gcloud auth print-access-token) || die 'アクセストークンを取れませんでした。「gcloud auth login」をやり直してください。'
  response=$(mktemp)
  trap 'rm -f "$response"' EXIT
  status=000
  attempt=1
  # API を有効にした直後は 403 になることがあるので、数回だけ待って再試行する。
  while [[ $attempt -le 4 ]]; do
    status=$(curl -sS -m 90 -o "$response" -w '%{http_code}' -X POST \
      -H "Authorization: Bearer $token" -H 'Content-Type: application/json' \
      "$endpoint" -d "$body") || status=000
    [[ $status == 403 || $status == 429 || $status == 503 ]] || break
    [[ $attempt -lt 4 ]] || break
    say "HTTP $status でした。API が使えるようになるのを待って、もう一度呼びます（$attempt/3）。"
    sleep 20
    attempt=$((attempt + 1))
  done
  if [[ $status == 200 ]]; then
    reply=$(grep -m 1 '"text"' "$response" | sed -e 's/^[[:space:]]*"text": *"//' -e 's/",\{0,1\}$//' || true)
    say "Gemini の返事: ${reply:-（本文を取り出せませんでした）}"
  else
    printf '失敗: Gemini の呼び出しが HTTP %s でした。\n' "$status" >&2
    grep -m 3 -E '"(message|status)"' "$response" >&2 || true
    die 'docs/google-cloud-credit.md の「詰まったとき」の表を見てください。'
  fi
fi

# --- 10. 使い方 ---
cat <<EOF

準備できました。プロジェクト: $project
スキルから Vertex AI を使うときは、次の環境変数を付けます。
  export GOOGLE_CLOUD_PROJECT=$project
  export GOOGLE_CLOUD_LOCATION=$location
終わったら、止めるために次を実行してください（AI には「クレジットの片付けをして」と頼めます）。
  bash scripts/gcp-credit-cleanup.sh
EOF

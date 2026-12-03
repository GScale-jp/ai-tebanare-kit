#!/bin/bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$root"
fail() { printf '失敗: %s\n' "$1" >&2; exit 1; }

expected_headings=$(printf '%s\n' '## 考え方' '## 実習の手順' '## 成果物' '## 合格条件' '## 宿題' '## 人が持つ判断')
skill_count=0
for file in skills/*/SKILL.md; do
  [[ -f $file ]] || fail 'SKILL.md が見つかりません。'
  skill_count=$((skill_count + 1))
  skill_dir=${file%/SKILL.md}
  skill=${skill_dir##*/}
  if [[ $skill == kurejitto-junbi ]]; then
    # 教材の対応が無い道具のスキル。冒頭の設定だけ確かめる。
    awk -v skill="$skill" '
      NR == 1 { if ($0 != "---") exit 1; next }
      $0 == "---" { closed = 1; exit }
      /^name:[[:space:]]*/ { if ($0 != "name: " skill) exit 1; names++ }
      /^description:[[:space:]]*[^[:space:]]/ { descriptions++ }
      END { if (!closed || names != 1 || descriptions != 1) exit 1 }
    ' "$file" || fail "$file の冒頭の設定に誤りがあります。"
    printf 'スキル: %s\n' "$skill"
    continue
  fi
  case "$skill" in
    hisho-calendar|henshin-shitagaki|mf-shiwake|himitsu-1password|kioku-seiri) ;;
    *) fail "未定義のスキル: $skill" ;;
  esac
  awk -v skill="$skill" '
    NR == 1 { if ($0 != "---") exit 1; next }
    $0 == "---" { closed = 1; exit }
    /^name:[[:space:]]*/ { if ($0 != "name: " skill) exit 1; names++ }
    /^description:[[:space:]]*[^[:space:]]/ { descriptions++ }
    END { if (!closed || names != 1 || descriptions != 1) exit 1 }
  ' "$file" || fail "$file の冒頭の設定に誤りがあります。"
  lesson="$skill_dir/references/lesson.md"
  [[ -f $lesson ]] || fail "$lesson がありません。"
  [[ $(head -n 1 "$lesson") == "# ${skill}（先生向け）" ]] || fail "$lesson のタイトルが違います。"
  headings=$(awk '/^##([[:space:]]|$)/ {print}' "$lesson")
  [[ $headings == "$expected_headings" ]] || fail "$lesson の見出しまたは順序が違います。"
  printf 'スキル・教材: %s\n' "$skill"
done
[[ $skill_count -eq 6 ]] || fail '必要なスキルが揃っていません。'

shell_files=()
while IFS= read -r -d '' file; do
  [[ -x $file ]] || fail "$file に実行権限がありません。"
  /bin/bash -n "$file"
  shell_files+=("$file")
done < <(find install harness skills scripts templates -type f -name '*.sh' -print0)
if command -v shellcheck >/dev/null 2>&1; then
  shellcheck -x "${shell_files[@]}"
  printf 'ShellCheck: %sファイル、警告なし\n' "${#shell_files[@]}"
else
  printf 'ShellCheck: 未導入のため省略（Bash構文は確認済み）\n'
fi

gcp_preview=$(bash scripts/gcp-credit-setup.sh --dry-run)
[[ $gcp_preview == *'gcloud billing budgets create'* && $gcp_preview == *':generateContent'* ]] ||
  fail 'gcp-credit-setup.sh の --dry-run が最後まで表示されません。'
[[ $gcp_preview == *'請求先'*'につなぎます'* ]] || fail 'gcp-credit-setup.sh の確認文が表示されません。'
printf 'GCP クレジット: setup の --dry-run を確認\n'

cal_preview=$(CODEX_HOME=$(mktemp -d) bash scripts/calendar-mcp-setup.sh --dry-run --tool codex --tool claude --tool agy)
[[ $cal_preview == *'http://127.0.0.1:8766/callback'* && $cal_preview == *'http://localhost:8765/callback'* && $cal_preview == *'https://antigravity.google/oauth-callback'* ]] ||
  fail 'calendar-mcp-setup.sh の --dry-run がリダイレクト URI を表示しません。'
printf 'Google カレンダー MCP: setup の --dry-run を確認\n'

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/home" "$scratch/案件 & 練習"
export HOME="$scratch/home"
bash install/install.sh --check
[[ -z $(ls -A "$HOME") ]] || fail '--check がHOMEを変更しました。'
# 1Password の設定ファイルにアカウントが0件でも、--check が最後の行まで出ること。
if command -v op >/dev/null 2>&1 && command -v node >/dev/null 2>&1; then
  mkdir "$scratch/opcfg"
  printf '{"accounts":null}\n' > "$scratch/opcfg/config"
  op_check=$(OP_CONFIG_DIR="$scratch/opcfg" bash install/install.sh --check) || fail '--check が op のアカウント0件で止まりました。'
  [[ $op_check == *'op アカウント'*'見つからない'* && $op_check == *'スキル ~/.claude/skills'* ]] ||
    fail '--check が op のアカウント0件のときに続きの行を出しません。'
  printf '{"accounts":[{"shorthand":"sample"}]}\n' > "$scratch/opcfg/config"
  op_check=$(OP_CONFIG_DIR="$scratch/opcfg" bash install/install.sh --check) || fail '--check が op のアカウント1件で止まりました。'
  [[ $op_check == *'op アカウント'*'追加済み（1件）'* ]] || fail '--check が op のアカウント1件を数えません。'
  printf '1Password: アカウント0件・1件で --check が最後まで出ることを確認\n'
fi
if [[ $(uname -s) == Darwin ]]; then
  bash harness/schedule.sh add kioku-seiri 08:09 --engine claude --weekday 1 \
    --workdir "$scratch/案件 & 練習" --dry-run > "$scratch/preview.plist"
  plutil -lint "$scratch/preview.plist"
  [[ $(plutil -extract StartCalendarInterval.Hour raw -o - "$scratch/preview.plist") == 8 ]]
  [[ $(plutil -extract StartCalendarInterval.Minute raw -o - "$scratch/preview.plist") == 9 ]]
  [[ $(plutil -extract StartCalendarInterval.Weekday raw -o - "$scratch/preview.plist") == 1 ]]
  [[ $(plutil -extract WorkingDirectory raw -o - "$scratch/preview.plist") == "$(cd "$scratch" && pwd -P)/案件 & 練習" ]]
fi
# WSL（Windows のタスク スケジューラー）分岐のプレビュー。どの OS でも確かめられる。
TEBANARE_PLATFORM=wsl bash harness/schedule.sh add kioku-seiri 08:09 --engine claude --weekday 1 \
  --workdir "$scratch/案件 & 練習" --dry-run > "$scratch/preview.schtasks"
grep -q '^schtasks.exe /Create /TN tebanare-kit-kioku-seiri /SC WEEKLY /D MON /ST 08:09 /TR "wsl.exe -d ' "$scratch/preview.schtasks"
grep -q 'harness/run-fresh.sh kioku-seiri --engine claude' "$scratch/preview.schtasks"
[[ -z $(ls -A "$HOME") ]] || fail '--dry-run がHOMEを変更しました。'
TEBANARE_PLATFORM=wsl bash harness/schedule.sh add kioku-seiri 08:09 --engine agy --dry-run |
  grep -q 'run-fresh.sh kioku-seiri --engine agy' || fail 'agy エンジンの定期実行プレビューが作れません。'
if command -v agy >/dev/null 2>&1; then
  agy plugin validate . >/dev/null || fail 'Antigravity プラグインの検査に失敗しました。'
  printf 'Antigravity プラグイン: 検査OK\n'
else
  printf 'Antigravity プラグイン: agy 未検出のため省略\n'
fi
[[ $(cat .claude-plugin/plugin.json .codex-plugin/plugin.json plugin.json | grep -c '"version": "1.0.0"') -eq 3 ]] ||
  fail '3つのマニフェストの version がそろっていません。'
cmp -s AGENTS.md rules/AGENTS.md || fail 'rules/AGENTS.md が AGENTS.md と一致しません。'
[[ ! -L rules/AGENTS.md ]] || fail 'rules/AGENTS.md はシンボリックリンクにしないでください（Windows で壊れます）。'
if command -v claude >/dev/null 2>&1; then
  claude plugin validate . >/dev/null || fail 'Claude Code プラグインの検査に失敗しました。'
  claude plugin validate .claude-plugin/marketplace.json >/dev/null || fail 'Claude Code の marketplace の検査に失敗しました。'
  printf 'Claude Code プラグイン: 検査OK\n'
else
  printf 'Claude Code プラグイン: claude 未検出のため省略\n'
fi
if command -v codex >/dev/null 2>&1; then
  python3 -c 'import json;[json.load(open(p)) for p in (".codex-plugin/plugin.json",".agents/plugins/marketplace.json")]' ||
    fail 'Codex のマニフェストが JSON として読めません。'
  printf 'Codex プラグイン: マニフェストの構文OK（install の確認は手動）\n'
else
  printf 'Codex プラグイン: codex 未検出のため省略\n'
fi
mkdir -p "$scratch/案件 & 練習/memory"
printf '# 練習\n架空の記述\n## 手順\n架空の記述\n## 手順\n' > "$scratch/案件 & 練習/memory/練習.md"
scan=$(bash skills/kioku-seiri/scripts/scan.sh "$scratch/案件 & 練習")
[[ $scan == *'同一行: 2行・4行'* && $scan == *'見出し重複: 3行・5行'* ]] ||
  fail '記憶の点検で重複が見つかりませんでした。'
printf '記憶の点検: 架空データで重複の行番号を確認\n'
if command -v node >/dev/null 2>&1; then
  node --check < skills/hisho-calendar/gas/Code.gs
  node -e 'JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))' skills/hisho-calendar/gas/appsscript.json
  printf 'GAS: コードと実行設定の構文を確認\n'
fi
if command -v node >/dev/null 2>&1; then
  # カレンダー MCP の中継: 構文、プラグイン定義の JSON、未ログイン時にログインの案内ツールが見えること。
  node --check bin/calendar-mcp-proxy.mjs
  node -e 'for (const p of process.argv.slice(1)) JSON.parse(require("fs").readFileSync(p, "utf8"))' .claude-plugin/mcp.json mcp_config.json .codex-plugin/mcp.json .claude-plugin/plugin.json ||
    fail 'カレンダー MCP のプラグイン定義が JSON として読めません。'
  proxy_out=$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}' '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' |
    CALENDAR_MCP_TOKEN_FILE="$scratch/none/token.json" CALENDAR_MCP_CLIENT_FILE="$scratch/none/client.json" CALENDAR_MCP_CLIENT_ID='' CALENDAR_MCP_CLIENT_SECRET='' node bin/calendar-mcp-proxy.mjs)
  [[ $proxy_out == *calendar_login* ]] || fail 'カレンダー MCP の中継が、未ログイン時にログインの案内を返しません。'
  # リポ直下に .mcp.json を置かない（置くと、このフォルダで Claude Code を開いた人に、プロジェクトの MCP として
  # 「承認待ち」「CLAUDE_PLUGIN_ROOT が未設定」の警告つきで拾われる）。Claude Code のプラグイン定義は plugin.json から読む。
  [[ ! -e .mcp.json ]] || fail 'リポ直下に .mcp.json があります。.claude-plugin/mcp.json に置いてください。'
  [[ $(node -e 'console.log(JSON.parse(require("fs").readFileSync(".claude-plugin/plugin.json","utf8")).mcpServers)') == ./.claude-plugin/mcp.json ]] ||
    fail '.claude-plugin/plugin.json の mcpServers が .claude-plugin/mcp.json を指していません。'
  printf 'Google カレンダー MCP: 中継の構文・定義・未ログイン時の応答を確認\n'
fi
# インストーラー: 見つかった道具ごとにプラグインが入り、2回目は飛ばし、--check が登録済みと表示すること（別の HOME で行う）。
plugin_home="$scratch/plugin-home"
mkdir "$plugin_home"
plugin_tools=()
for tool in claude codex agy; do command -v "$tool" >/dev/null 2>&1 && plugin_tools+=("$tool"); done
if [[ ${#plugin_tools[@]} -gt 0 ]]; then
  run_install() { HOME="$plugin_home" env -u CLAUDE_CONFIG_DIR -u CODEX_HOME bash install/install.sh "$@"; }
  run_install --plugins >/dev/null || fail 'install.sh --plugins が失敗しました。'
  second=$(run_install --plugins) || fail 'install.sh --plugins の2回目が失敗しました。'
  report=$(run_install --check)
  for tool in "${plugin_tools[@]}"; do
    [[ $second == *"$tool: プラグインは登録済みです"* ]] || fail "$tool: 2回目が登録済みとして飛ばされていません。"
    [[ $report == *"$tool プラグイン"*"登録済み"* ]] || fail "$tool: --check が登録済みと表示しません。"
  done
  printf 'インストーラー: %s にプラグインを登録し、2回目は飛ばすことを確認\n' "${plugin_tools[*]}"
else
  printf 'インストーラー: claude・codex・agy が未検出のためプラグイン登録の確認は省略\n'
fi
printf '点検完了\n'

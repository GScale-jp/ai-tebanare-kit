#!/bin/bash
# Google の公式リモート MCP サーバー（カレンダー）を、使う AI の道具に登録する。
# Client Secret は画面にもログにも出さず、コマンドの引数にも載せない。
set -euo pipefail
umask 077

readonly URL=https://calendarmcp.googleapis.com/mcp/v1
readonly NAME=calendar
readonly CLAUDE_PORT=8765
readonly CODEX_PORT=8766
readonly AGY_REDIRECT=https://antigravity.google/oauth-callback

say() { printf '%s\n' "$*"; }
die() { printf '失敗: %s\n' "$*" >&2; exit 1; }
usage() {
  cat >&2 <<'USAGE'
使い方: calendar-mcp-setup.sh [--tool codex|claude|agy]... [--client-id ID] [--id-ref op://...] [--secret-ref op://...] [--dry-run]

  --tool        登録する道具（何回でも指定できます。省略すると、入っている道具すべて）
  --client-id   Google Cloud で作った OAuth クライアントの Client ID
  --id-ref      Client ID を 1Password から読む参照（op://保管庫/項目/フィールド）
  --secret-ref  Client Secret を 1Password から読む参照
  --dry-run     何も変えずに、やることだけを表示する

環境変数 CALENDAR_MCP_CLIENT_ID・CALENDAR_MCP_CLIENT_SECRET でも渡せます。
どれも無ければ、Client ID は入力、Client Secret は画面に出ない入力で聞きます。
USAGE
  exit 2
}

tools=()
client_id=${CALENDAR_MCP_CLIENT_ID:-}
secret=${CALENDAR_MCP_CLIENT_SECRET:-}
id_ref=
secret_ref=
dry=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --tool) [[ $# -ge 2 ]] || usage; tools+=("$2"); shift 2 ;;
    --client-id) [[ $# -ge 2 ]] || usage; client_id=$2; shift 2 ;;
    --id-ref) [[ $# -ge 2 ]] || usage; id_ref=$2; shift 2 ;;
    --secret-ref) [[ $# -ge 2 ]] || usage; secret_ref=$2; shift 2 ;;
    --dry-run) dry=true; shift ;;
    *) usage ;;
  esac
done
: "${HOME:?HOME を設定してください}"
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin"
has() { command -v "$1" >/dev/null 2>&1; }

for t in ${tools[@]+"${tools[@]}"}; do
  case "$t" in codex|claude|agy) ;; *) die "--tool は codex・claude・agy のどれかです: $t" ;; esac
done
if [[ ${#tools[@]} -eq 0 ]]; then
  for t in codex claude agy; do has "$t" && tools+=("$t"); done
fi
[[ ${#tools[@]} -gt 0 ]] || die 'Codex・Claude Code・Antigravity（agy）のどれも見つかりません。先に install/install.sh を実行してください。'

# 1Password の参照から値を読む。値は変数に受けるだけで、表示しない。
read_ref() {
  has op || die "1Password CLI（op）が必要です: $1"
  op read "$1" || die "1Password から読めませんでした: $1"
}
[[ -z $id_ref ]] || client_id=$(read_ref "$id_ref")
if [[ -z $client_id ]]; then
  if "$dry"; then
    client_id=CLIENT_ID.apps.googleusercontent.com
  else
    read -r -p 'Client ID: ' client_id </dev/tty || die 'Client ID が読めません。'
  fi
fi
if [[ -n $secret_ref ]] && ! "$dry"; then
  secret=$(read_ref "$secret_ref")
fi
if [[ -z $secret ]]; then
  if "$dry"; then
    secret=DRY_RUN_SECRET
  else
    read -r -s -p 'Client Secret（入力は画面に出ません）: ' secret </dev/tty || die 'Client Secret が読めません。'
    printf '\n'
  fi
fi
[[ -n $client_id && -n $secret ]] || die 'Client ID と Client Secret の両方が必要です。'
# 設定ファイルにそのまま書くので、英数字と . _ ~ - だけを許す。
[[ $client_id =~ ^[A-Za-z0-9._~-]+$ && $secret =~ ^[A-Za-z0-9._~-]+$ ]] ||
  die 'Client ID か Client Secret に使えない文字があります（コピーのとき前後の空白や引用符が入っていないか確かめてください）。'
[[ $client_id == *.apps.googleusercontent.com ]] ||
  say '注意: Client ID の末尾が .apps.googleusercontent.com ではありません。Client Secret と取り違えていないか確かめてください。' >&2

if "$dry"; then say '--dry-run: 何も変更しません。次の登録を行います（Client Secret は伏せています）。'; fi

setup_codex() {
  local home=${CODEX_HOME:-$HOME/.codex} config
  config=$home/config.toml
  if [[ -f $config ]] && grep -Eq "^[[:space:]]*\[[[:space:]]*mcp_servers[[:space:]]*\.[[:space:]]*[\"']?${NAME}[\"']?[[:space:]]*(\.|\])" "$config"; then
    say "Codex: すでに $NAME が登録されています（直すなら codex mcp remove $NAME のあとにやり直し）。"
    return 0
  fi
  say "Codex: $config に $NAME を追記します（Client Secret はこのファイルに平文で入るので、共有しないでください）。"
  if "$dry"; then return 0; fi
  mkdir -p "$home"
  # 既存ファイルの権限が広くても、秘密を書く前に 600 にする。追記の前に元の内容を控える。
  touch "$config"
  chmod 600 "$config"
  cp -p "$config" "$config.bak-calendar-mcp"
  chmod 600 "$config.bak-calendar-mcp"
  {
    printf '\n[mcp_servers.%s]\nurl = "%s"\n' "$NAME" "$URL"
    printf 'scopes = ["https://www.googleapis.com/auth/calendar.events", "https://www.googleapis.com/auth/calendar.calendarlist.readonly", "https://www.googleapis.com/auth/calendar.events.freebusy", "https://www.googleapis.com/auth/calendar.events.readonly", "offline_access"]\n'
    printf '\n[mcp_servers.%s.oauth]\nclient_id = "%s"\nclient_secret = "%s"\ncallback_url = "http://127.0.0.1:%s/callback"\n' "$NAME" "$client_id" "$secret" "$CODEX_PORT"
  } >> "$config"
  chmod 600 "$config"
  say "Codex: 次に  codex mcp login $NAME  を実行し、ブラウザで Google にログインしてください。"
}

setup_claude() {
  local json=${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json
  if has node && [[ -f $json ]] &&
    node -e 'const c=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));process.exit(c.mcpServers&&c.mcpServers[process.argv[2]]?0:1)' "$json" "$NAME"; then
    say "Claude Code: すでに $NAME が登録されています（直すなら claude mcp remove -s user $NAME のあとにやり直し）。"
    return 0
  fi
  say "Claude Code: 全プロジェクト共通（user）で $NAME を登録します。コールバックのポートは ${CLAUDE_PORT} です。"
  if "$dry"; then return 0; fi
  local out
  out=$(MCP_CLIENT_SECRET="$secret" claude mcp add --transport http --client-id "$client_id" --client-secret \
    --callback-port "$CLAUDE_PORT" -s user "$NAME" "$URL" </dev/null 2>&1) || { printf '%s\n' "$out" >&2; die 'claude mcp add に失敗しました。'; }
  printf '%s\n' "$out"
  [[ $out != *"couldn't be saved"* ]] ||
    die "Client Secret を安全な保管先に保存できませんでした。claude mcp remove -s user $NAME のあと、ログインしたふつうのターミナルでやり直してください。"
  say 'Claude Code: 次に claude を起動し、/mcp から calendar を選んで Authenticate（ログイン）してください。'
}

setup_agy() {
  local file=$HOME/.gemini/config/mcp_config.json
  if "$dry"; then
    say "Antigravity: $file の mcpServers.$NAME に追記します（リダイレクト URI は ${AGY_REDIRECT}）。"
    return 0
  fi
  has node || die 'Antigravity の設定を書くには node が必要です。'
  mkdir -p "${file%/*}"
  AGY_ID=$client_id AGY_SECRET=$secret node -e '
    const fs = require("fs"); const [file, name, url] = process.argv.slice(1);
    let c = {};
    if (fs.existsSync(file)) { try { c = JSON.parse(fs.readFileSync(file, "utf8")); } catch (e) { console.error("既存の設定が JSON として読めないので、手で直してください: " + file); process.exit(3); } }
    c.mcpServers = c.mcpServers || {};
    if (c.mcpServers[name]) { console.log("Antigravity: すでに " + name + " が登録されています（直すなら " + file + " の " + name + " を消してからやり直し）。"); process.exit(0); }
    c.mcpServers[name] = { serverUrl: url, oauth: { clientId: process.env.AGY_ID, clientSecret: process.env.AGY_SECRET } };
    if (fs.existsSync(file)) { fs.copyFileSync(file, file + ".bak-calendar-mcp"); fs.chmodSync(file + ".bak-calendar-mcp", 0o600); }
    const tmp = file + ".tmp-calendar-mcp";
    fs.writeFileSync(tmp, JSON.stringify(c, null, 2) + "\n", { mode: 0o600 });
    fs.chmodSync(tmp, 0o600);
    fs.renameSync(tmp, file);
    console.log("Antigravity: " + file + " に " + name + " を書きました（Client Secret を含むので共有しないでください）。");
  ' "$file" "$NAME" "$URL" || die 'Antigravity の設定を書けませんでした。'
  say 'Antigravity: 次に agy を起動し、/mcp から calendar を選んで Authenticate し、表示されたコードを貼ってください。'
}

for t in "${tools[@]}"; do "setup_$t"; done
say ''
say 'Google Cloud の OAuth クライアントの「承認済みのリダイレクト URI」に、使う道具の分だけ次を登録してあるか確かめてください。'
for t in "${tools[@]}"; do
  case "$t" in
    codex) say "  Codex        http://127.0.0.1:$CODEX_PORT/callback" ;;
    claude) say "  Claude Code  http://localhost:$CLAUDE_PORT/callback" ;;
    agy) say "  Antigravity  $AGY_REDIRECT" ;;
  esac
done
say '手順は docs/google-calendar-mcp.md にあります。'

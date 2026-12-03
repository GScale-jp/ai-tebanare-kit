#!/bin/bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
check=false
yes=false
legacy=false
plugins_only=false
calendar=false
for arg in "$@"; do
  case "$arg" in
    --check) check=true ;;
    --yes) yes=true ;;
    --also-codex-legacy) legacy=true ;;
    --plugins) plugins_only=true ;;
    --calendar) calendar=true ;;
    *) printf '使い方: install.sh [--check] [--yes] [--also-codex-legacy] [--plugins] [--calendar]\n  --plugins   見つかった道具（Claude Code・Codex・Antigravity）にこのキットのプラグインだけを登録する\n  --calendar  プラグインの登録、Client ID/Secret の保存、Google へのログインまでを1本で行う（任意）\n' >&2; exit 2 ;;
  esac
done
: "${HOME:?HOME を設定してください}"
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin"
cd "$root"

os=$(uname -s)
case "$os" in
  Darwin|Linux) ;;
  *) printf 'このインストーラーは Mac と Linux（Windows は WSL2 の Ubuntu）用です。\n' >&2; exit 1 ;;
esac

is_wsl() {
  [[ $os == Linux ]] && { [[ -n ${WSL_DISTRO_NAME:-} ]] || grep -qi microsoft /proc/version 2>/dev/null; }
}

os_label() {
  if [[ $os == Darwin ]]; then
    printf 'macOS'
  elif is_wsl; then
    printf 'Linux（WSL2・%s）' "${WSL_DISTRO_NAME:-不明}"
  else
    printf 'Linux（WSL ではない）'
  fi
}

has() {
  command -v "$1" >/dev/null 2>&1
}

has_chromium() {
  has node && node -e 'const fs = require("fs");
    fs.accessSync(require("./node_modules/playwright").chromium.executablePath(), fs.constants.X_OK);' >/dev/null 2>&1
}

check_row() {
  local tool=$1 note=
  # Claude Code・Antigravity・gcloud は使う人だけ入れればよい（Codex だけでも動く）。
  case "$tool" in claude|agy|gcloud) note='（任意）' ;; esac
  if is_installed "$tool"; then
    printf '%-24s %s\n' "$tool" "確認済み$note"
  else
    printf '%-24s %s\n' "$tool" "未検出$note"
  fi
}

has_git() {
  [[ $os == Darwin ]] || { has git; return; }
  local path
  path=$(command -v git) || return 1
  [[ $path != /usr/bin/git ]] || xcode-select -p >/dev/null 2>&1
}

is_installed() {
  case "$1" in
    git) has_git ;;
    node) has node && has npm && has npx ;;
    'Playwright Chromium') has_chromium ;;
    apt-get) has apt-get ;;
    *) has "$1" ;;
  esac
}

readonly KIT_PLUGIN=ai-tebanare-kit
readonly KIT_MARKETPLACE=gscale-kits

# このキットのプラグイン（スキルと、任意の Google カレンダー MCP「calendar」）が、道具に登録済みかを設定ファイルで見る。
# CLI は呼ばず、HOME を変えない（--check が何も書かないため）。
plugin_registered() {
  case "$1" in
    claude) grep -qs "\"$KIT_PLUGIN@" "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json" ;;
    codex) grep -Eqs "^[[:space:]]*\[[[:space:]]*plugins[[:space:]]*\.[[:space:]]*[\"']?$KIT_PLUGIN@" "${CODEX_HOME:-$HOME/.codex}/config.toml" ;;
    agy) [[ -f $HOME/.gemini/config/plugins/$KIT_PLUGIN/mcp_config.json ]] ;;
  esac
}

# 旧方式（scripts/calendar-mcp-setup.sh）で calendar が直接登録されているか。
calendar_legacy_registered() {
  local cfg
  case "$1" in
    codex)
      cfg=${CODEX_HOME:-$HOME/.codex}/config.toml
      grep -Eqs '^[[:space:]]*\[[[:space:]]*mcp_servers[[:space:]]*\.[[:space:]]*["'"'"']?calendar["'"'"']?[[:space:]]*(\.|\])' "$cfg" && grep -qs 'calendarmcp\.googleapis\.com' "$cfg" ;;
    claude)
      has node && node -e 'const c=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));const e=c.mcpServers&&c.mcpServers.calendar;process.exit(e&&JSON.stringify(e).includes("calendarmcp.googleapis.com")?0:1)' "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" 2>/dev/null ;;
    agy)
      has node && node -e 'const c=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));const e=c.mcpServers&&c.mcpServers.calendar;process.exit(e&&JSON.stringify(e).includes("calendarmcp.googleapis.com")?0:1)' "$HOME/.gemini/config/mcp_config.json" 2>/dev/null ;;
  esac
}

# カレンダー接続の保存先（3つの道具で共通。中継 bin/calendar-mcp-proxy.mjs と同じ場所）。
calendar_token_file() {
  printf '%s' "${CALENDAR_MCP_TOKEN_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/ai-tebanare-kit/calendar-mcp-token.json}"
}
calendar_client_file() {
  local token
  token=$(calendar_token_file)
  printf '%s' "${CALENDAR_MCP_CLIENT_FILE:-${token%/*}/calendar-mcp-client.json}"
}
calendar_mcp_logged_in() {
  [[ -s $(calendar_token_file) ]]
}
# 保存済みの Client ID と Client Secret があるか（環境変数だけの値は、その場かぎりなので数えない）。
calendar_values_present() {
  [[ -s $(calendar_client_file) ]]
}

# カレンダー接続の状態（未設定（任意）／値あり／ログイン済み）。
calendar_state() {
  if calendar_mcp_logged_in; then
    printf 'ログイン済み'
  elif calendar_values_present; then
    printf '値あり（未ログイン。続きは bash install/install.sh --calendar）'
  else
    printf '未設定（任意。使うなら bash install/install.sh --calendar）'
  fi
}

calendar_mcp_rows() {
  local tool shown=false
  for tool in claude codex agy; do
    is_installed "$tool" || continue
    shown=true
    if plugin_registered "$tool"; then
      printf '%-24s %s\n' "$tool プラグイン" "登録済み・カレンダー接続: $(calendar_state)"
    elif calendar_legacy_registered "$tool"; then
      printf '%-24s %s\n' "$tool プラグイン" "未登録（旧方式 calendar-mcp-setup.sh で calendar は登録済み）。入れるなら bash install/install.sh"
    else
      printf '%-24s %s\n' "$tool プラグイン" '未登録。入れるなら bash install/install.sh'
    fi
  done
  "$shown" || printf '%-24s %s\n' 'プラグイン' '道具（claude・codex・agy）が未検出です。先に道具を入れてください'
}

# 1Password CLI にアカウントが追加済みか。op を呼ぶとアプリの確認待ちで止まることがあるので、
# op と同じ順（OP_CONFIG_DIR → ~/.op → XDG_CONFIG_HOME/op → ~/.config/op）で設定フォルダを1つに決め、
# その config の accounts の件数だけを node で数える（値・サインインの操作には触れない）。
op_account_row() {
  has op || return 0
  local dir config count
  if [[ -n ${OP_CONFIG_DIR:-} ]]; then dir=$OP_CONFIG_DIR
  elif [[ -d $HOME/.op ]]; then dir=$HOME/.op
  elif [[ -n ${XDG_CONFIG_HOME:-} && -d $XDG_CONFIG_HOME/op ]]; then dir=$XDG_CONFIG_HOME/op
  else dir=$HOME/.config/op
  fi
  config=$dir/config
  if [[ ! -f $config ]]; then
    printf '%-24s %s\n' 'op アカウント' '見つからない（アプリとの連携だけなら普通）。op vault list で確認。手順は docs/1password-setup.md'
    return 0
  fi
  if ! has node; then
    printf '%-24s %s\n' 'op アカウント' '要確認（node が無いため数えられません）。op vault list で確認'
    return 0
  fi
  count=$(node -e 'try { const c = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")); console.log(Array.isArray(c.accounts) ? c.accounts.length : 0); } catch (e) { console.log("x"); }' "$config" 2>/dev/null || printf 'x')
  if [[ $count == x ]]; then
    printf '%-24s %s\n' 'op アカウント' '要確認（設定ファイルを読めません）。op vault list で確認'
  elif [[ $count -gt 0 ]]; then
    printf '%-24s %s\n' 'op アカウント' "追加済み（${count}件）"
  else
    printf '%-24s %s\n' 'op アカウント' '見つからない（アプリとの連携だけなら普通）。op vault list で確認。手順は docs/1password-setup.md'
  fi
}

# スキルのリンク（~/.agents/skills と ~/.claude/skills）が、このキットを指しているか。
skill_link_rows() {
  local destination total linked skill
  for destination in "$HOME/.agents/skills" "$HOME/.claude/skills"; do
    total=0
    linked=0
    for skill in "$root"/skills/*; do
      [[ -f $skill/SKILL.md ]] || continue
      total=$((total + 1))
      if [[ -L $destination/${skill##*/} && $destination/${skill##*/} -ef $skill ]]; then linked=$((linked + 1)); fi
    done
    if [[ $linked -eq $total ]]; then
      printf '%-24s %s\n' "スキル ~${destination#"$HOME"}" "${linked}/${total} 件がこのキットを指す"
    else
      printf '%-24s %s\n' "スキル ~${destination#"$HOME"}" "${linked}/${total} 件がこのキットを指す（プラグインで使うなら不要。短い名前で呼ぶなら bash install/install.sh）"
    fi
  done
}

if "$check"; then
  printf '%-24s %s\n' '道具' '点検結果'
  printf '%-24s %s\n' 'OS' "$(os_label)"
  if [[ $os == Darwin ]]; then pkg=brew; else pkg=apt-get; fi
  for tool in "$pkg" git gh node npm npx codex claude agy gcloud op 'Playwright Chromium'; do check_row "$tool"; done
  op_account_row
  skill_link_rows
  calendar_mcp_rows
  exit 0
fi

if [[ $os == Linux ]] && ! is_wsl; then
  printf '注意: WSL ではない Linux です。apt が使える Ubuntu/Debian 系なら動きます。\n' >&2
fi

confirm() {
  local answer
  "$yes" && return 0
  printf '%s を入れますか [y/N] ' "$1" >&2
  read -r answer || return 1
  [[ $answer == y || $answer == Y ]]
}

# ---- プラグインの登録（見つかった道具ごと。登録済みなら飛ばすので、何度流しても同じ）----
# 各 CLI の公式コマンド: claude plugin marketplace add / claude plugin install、codex plugin marketplace add / codex plugin add、agy plugin install。
# キットのフォルダ（このクローン）をそのまま登録元にする。

plugin_cmd_fail() {
  # $1=説明、$2=コマンドの出力。失敗の原因が分かるように出力を残す。
  printf '警告: %s に失敗しました。\n%s\n' "$1" "$2" >&2
}

install_plugin_claude() {
  local out
  if ! claude plugin marketplace list --json 2>/dev/null </dev/null | grep -q "\"name\": \"$KIT_MARKETPLACE\""; then
    out=$(claude plugin marketplace add "$root" </dev/null 2>&1) || { plugin_cmd_fail 'Claude Code のマーケットプレイス登録' "$out"; return 1; }
  fi
  out=$(claude plugin install "$KIT_PLUGIN@$KIT_MARKETPLACE" </dev/null 2>&1) || { plugin_cmd_fail 'Claude Code のプラグイン導入' "$out"; return 1; }
}

install_plugin_codex() {
  local out
  if ! grep -Eqs "^\[marketplaces\.[\"']?${KIT_MARKETPLACE}[\"']?\]" "${CODEX_HOME:-$HOME/.codex}/config.toml"; then
    out=$(codex plugin marketplace add "$root" </dev/null 2>&1) || { plugin_cmd_fail 'Codex のマーケットプレイス登録' "$out"; return 1; }
  fi
  out=$(codex plugin add "$KIT_PLUGIN@$KIT_MARKETPLACE" </dev/null 2>&1) || { plugin_cmd_fail 'Codex のプラグイン導入' "$out"; return 1; }
}

install_plugin_agy() {
  # agy は指定フォルダを丸ごと複製する。作業メモ（work/）・ログ・.git・node_modules は持ち込まないよう、きれいな複製から入れる。
  local stage out status=0
  stage=$(mktemp -d) || return 1
  if tar -C "$root" --exclude=./.git --exclude=./work --exclude=./logs --exclude=./out --exclude=./node_modules \
      --exclude=./.env --exclude=./.env.op --exclude='*.local' --exclude=.DS_Store \
      --exclude=./input --exclude=./memory --exclude=./projects --exclude=./.cross-review-tmp -cf - . | tar -C "$stage" -xf -; then
    out=$(agy plugin install "$stage" </dev/null 2>&1) || { plugin_cmd_fail 'Antigravity のプラグイン導入' "$out"; status=1; }
  else
    printf '警告: Antigravity 用のキットの複製に失敗しました。\n' >&2
    status=1
  fi
  rm -rf "$stage"
  return "$status"
}

install_plugins() {
  local tool found=false
  for tool in claude codex agy; do
    has "$tool" || continue
    found=true
    if plugin_registered "$tool"; then
      printf '%s: プラグインは登録済みです（飛ばします）\n' "$tool"
      continue
    fi
    printf '%s: このキットのプラグインを登録します\n' "$tool"
    case "$tool" in
      claude) install_plugin_claude || : ;;
      codex) install_plugin_codex || : ;;
      agy) install_plugin_agy || : ;;
    esac
    if plugin_registered "$tool"; then
      printf '%s: 登録しました。道具を起動し直すと使えます\n' "$tool"
    else
      printf '警告: %s にプラグインを登録できませんでした。\n' "$tool" >&2
      incomplete=1
    fi
  done
  "$found" || { printf '登録できる道具（claude・codex・agy）が見つかりません。先に道具を入れてから、もう一度実行してください。\n' >&2; return 1; }
}

# ---- カレンダー接続（任意）: プラグインの登録 → Client ID/Secret の保存 → ブラウザでログイン ----
# 値とログイン情報は ~/.config/ai-tebanare-kit/ に本人だけが読める権限で置く。3つの道具が同じ場所を使う。
calendar_connect() {
  local proxy=$root/bin/calendar-mcp-proxy.mjs answer
  has node || { printf 'Node.js 18 以上が必要です。先に bash install/install.sh を実行してください。\n' >&2; return 1; }
  node -e 'process.exit(Number(process.versions.node.split(".")[0]) >= 18 ? 0 : 1)' ||
    { printf 'Node.js 18 以上が必要です（いまは %s）。\n' "$(node --version)" >&2; return 1; }
  install_plugins || return 1
  printf '\n--- Google カレンダーの接続 ---\n'
  printf '先に Google Cloud で OAuth クライアントを作り、Client ID と Client Secret を手元に用意してください（docs/google-calendar-mcp.md の「1.」）。\n'
  if calendar_values_present; then
    printf '保存済みの Client ID と Client Secret があります（%s）。\n' "$(calendar_client_file)"
    answer=n
    if ! "$yes" && [[ -t 0 ]]; then
      printf '入れ直しますか [y/N] ' >&2
      read -r answer || answer=n
    fi
    if [[ $answer == y || $answer == Y ]]; then
      node "$proxy" setup || return 1
      node "$proxy" logout >/dev/null || true # 前の値で取ったログイン情報は使えないので消す
    fi
  else
    node "$proxy" setup || return 1
    node "$proxy" logout >/dev/null || true # 前の値で取ったログイン情報が残っていても使わない
  fi
  if calendar_mcp_logged_in; then
    printf 'ログイン済みです（やり直すなら node "%s" logout のあとにもう一度）。\n' "$proxy"
  else
    printf 'ブラウザで Google にログインします。表示された URL を開いて許可してください。\n'
    node "$proxy" login || return 1
  fi
  printf '\n接続の状態:\n'
  calendar_mcp_rows
  printf '道具を起動し直して「calendar の list_calendars を呼んで」と頼むと、つながったか確かめられます。\n'
}

incomplete=0
if "$plugins_only" || "$calendar"; then
  if "$calendar"; then calendar_connect || incomplete=1; else install_plugins || incomplete=1; fi
  exit "$incomplete"
fi

install_brew() {
  local source
  source=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh) || return 1
  if "$yes"; then
    NONINTERACTIVE=1 /bin/bash -c "$source"
  else
    /bin/bash -c "$source"
  fi
}

SUDO=
if [[ $os == Linux && $(id -u) -ne 0 ]]; then SUDO=sudo; fi

apt_install() {
  has apt-get || { printf 'apt-get が必要です（Ubuntu を使ってください）。\n' >&2; return 1; }
  $SUDO apt-get update && $SUDO apt-get install -y "$@"
}

install_node_linux() {
  # Ubuntu 標準の Node.js は古いので、公式の NodeSource（22系）から入れる。
  apt_install curl ca-certificates gnupg || return 1
  curl -fsSL https://deb.nodesource.com/setup_22.x | ${SUDO:+$SUDO -E} bash - || return 1
  $SUDO apt-get install -y nodejs
}

install_op_linux() {
  # 1Password 公式の apt リポジトリ（https://developer.1password.com/docs/cli/get-started/）
  apt_install curl gnupg ca-certificates || return 1
  curl -sS https://downloads.1password.com/linux/keys/1password.asc | $SUDO gpg --batch --yes --dearmor --output /usr/share/keyrings/1password-archive-keyring.gpg || return 1
  local arch
  arch=$(dpkg --print-architecture)
  printf 'deb [arch=%s signed-by=/usr/share/keyrings/1password-archive-keyring.gpg] https://downloads.1password.com/linux/debian/%s stable main\n' "$arch" "$arch" | $SUDO tee /etc/apt/sources.list.d/1password.list >/dev/null || return 1
  $SUDO mkdir -p /etc/debsig/policies/AC2D62742012EA22/ /usr/share/debsig/keyrings/AC2D62742012EA22 || return 1
  curl -sS https://downloads.1password.com/linux/debian/debsig/1password.pol | $SUDO tee /etc/debsig/policies/AC2D62742012EA22/1password.pol >/dev/null || return 1
  curl -sS https://downloads.1password.com/linux/keys/1password.asc | $SUDO gpg --batch --yes --dearmor --output /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg || return 1
  $SUDO apt-get update && $SUDO apt-get install -y 1password-cli
}

install_formula() {
  if [[ $os == Linux ]]; then
    case "$1" in
      1password-cli) install_op_linux ;;
      *) apt_install "$@" ;;
    esac
    return
  fi
  has brew || { printf 'Homebrew が必要です。\n' >&2; return 1; }
  brew install "$@"
}

install_codex() {
  has npm || { printf 'npm が必要です。\n' >&2; return 1; }
  local npm_prefix
  if [[ $os == Linux ]]; then
    # sudo なしで入れるため、ホーム配下（~/.local）に入れる。
    npm_prefix=$HOME/.local
    npm install -g --prefix "$npm_prefix" @openai/codex || return 1
  else
    npm install -g @openai/codex || return 1
    npm_prefix=$(npm prefix -g) || return 1
  fi
  export PATH="$PATH:$npm_prefix/bin"
}

install_chromium() {
  if ! has npm || ! has npx; then
    printf 'npm と npx が必要です。\n' >&2
    return 1
  fi
  if [[ ! -f node_modules/playwright/package.json ]]; then
    npm install --no-save --no-package-lock playwright || return 1
  fi
  if [[ $os == Linux ]]; then
    npx playwright install --with-deps chromium
  else
    npx playwright install chromium
  fi
}

install_tool() {
  case "$1" in
    brew) install_brew ;;
    node) if [[ $os == Linux ]]; then install_node_linux; else install_formula node; fi ;;
    codex) install_codex ;;
    op) install_formula 1password-cli ;;
    'Playwright Chromium') install_chromium ;;
    *) install_formula "$1" ;;
  esac
}

if [[ $os == Linux ]] && ! has apt-get; then
  printf '警告: apt-get がありません。Ubuntu（WSL2）で実行してください。\n' >&2
  exit 1
fi
ensure() {
  local tool=$1 label=$2
  if is_installed "$tool"; then return 0; fi
  if confirm "$label"; then
    if install_tool "$tool" && is_installed "$tool"; then return 0; fi
    printf '警告: %s の導入または確認に失敗しました。\n' "$label" >&2
  else
    printf '未導入のまま進みます: %s\n' "$label" >&2
  fi
  incomplete=1
}

if [[ $os == Darwin ]]; then ensure brew Homebrew; fi
ensure git git
ensure gh gh
ensure node Node.js
ensure codex 'Codex CLI'
ensure op '1Password CLI'
ensure 'Playwright Chromium' 'Playwright Chromium'

if ! has gcloud; then
  printf '任意: Google Cloud のクレジットを使う人は gcloud が要ります（入れ方は docs/google-cloud-credit.md）。\n'
fi

link_skills() {
  local destination=$1 skill target
  mkdir -p "$destination"
  for skill in "$root"/skills/*; do
    [[ -f $skill/SKILL.md ]] || continue
    target="$destination/${skill##*/}"
    if [[ -L $target && $(readlink "$target") == "$skill" ]]; then continue; fi
    if [[ -e $target || -L $target ]]; then
      printf '警告: 既存の項目を残しました: %s\n' "$target" >&2
      continue
    fi
    ln -s "$skill" "$target"
    printf 'リンク作成: %s\n' "$target"
  done
}

link_skills "$HOME/.agents/skills"
link_skills "$HOME/.claude/skills"
install_plugins || :
if "$legacy"; then
  if [[ -d $HOME/.codex/skills ]]; then
    link_skills "$HOME/.codex/skills"
  else
    printf '警告: 既存の ~/.codex/skills がないためスキップしました。\n' >&2
  fi
fi
exit "$incomplete"

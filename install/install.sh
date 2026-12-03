#!/bin/bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
check=false
yes=false
legacy=false
for arg in "$@"; do
  case "$arg" in
    --check) check=true ;;
    --yes) yes=true ;;
    --also-codex-legacy) legacy=true ;;
    *) printf '使い方: install.sh [--check] [--yes] [--also-codex-legacy]\n' >&2; exit 2 ;;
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

# Google カレンダーの MCP（任意）が、使う道具に登録済みかを設定ファイルで見る（CLI は呼ばず、HOME を変えない）。
# 本線は、このキットのプラグインを入れること（プラグインが calendar を同梱する）。旧方式（scripts/calendar-mcp-setup.sh）の登録も○にする。
calendar_mcp_registered() {
  local cfg
  case "$1" in
    codex)
      cfg=${CODEX_HOME:-$HOME/.codex}/config.toml
      grep -Eqs '^[[:space:]]*\[[[:space:]]*plugins[[:space:]]*\.[[:space:]]*["'"'"']?ai-tebanare-kit@' "$cfg" && return 0
      grep -Eqs '^[[:space:]]*\[[[:space:]]*mcp_servers[[:space:]]*\.[[:space:]]*["'"'"']?calendar["'"'"']?[[:space:]]*(\.|\])' "$cfg" && grep -qs 'calendarmcp\.googleapis\.com' "$cfg" ;;
    claude)
      grep -qs 'ai-tebanare-kit@' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json" && return 0
      has node && node -e 'const c=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));const e=c.mcpServers&&c.mcpServers.calendar;process.exit(e&&JSON.stringify(e).includes("calendarmcp.googleapis.com")?0:1)' "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" 2>/dev/null ;;
    agy)
      [[ -f $HOME/.gemini/config/plugins/ai-tebanare-kit/mcp_config.json ]] && return 0
      has node && node -e 'const c=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));const e=c.mcpServers&&c.mcpServers.calendar;process.exit(e&&JSON.stringify(e).includes("calendarmcp.googleapis.com")?0:1)' "$HOME/.gemini/config/mcp_config.json" 2>/dev/null ;;
  esac
}

# プラグイン方式のログイン情報（3つの道具で共通のファイル）があるか。
calendar_mcp_logged_in() {
  [[ -s ${CALENDAR_MCP_TOKEN_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/ai-tebanare-kit/calendar-mcp-token.json} ]]
}

calendar_mcp_rows() {
  local tool shown=false
  for tool in codex claude agy; do
    is_installed "$tool" || continue
    shown=true
    if calendar_mcp_registered "$tool"; then
      if calendar_mcp_logged_in; then
        printf '%-24s %s\n' "Google カレンダー MCP" "○ ${tool} に登録済み・ログイン情報あり（実際につながるかは手順書の「4.」で確認）"
      else
        printf '%-24s %s\n' "Google カレンダー MCP" "△ ${tool} に登録済み・ログイン情報なし（任意。使うなら: docs/google-calendar-mcp.md の「3. 値を渡してログインする」）"
      fi
    else
      printf '%-24s %s\n' "Google カレンダー MCP" "未設定（任意）: ${tool} に未登録。使うなら ${tool} にこのキットのプラグインを入れる（README の「プラグインとして入れる」）"
    fi
  done
  "$shown" || printf '%-24s %s\n' "Google カレンダー MCP" '未設定（任意）: 使う AI の道具が未検出。使うなら先に道具を入れてから、そのプラグインを入れる'
}

if "$check"; then
  printf '%-24s %s\n' '道具' '点検結果'
  printf '%-24s %s\n' 'OS' "$(os_label)"
  if [[ $os == Darwin ]]; then pkg=brew; else pkg=apt-get; fi
  for tool in "$pkg" git gh node npm npx codex claude agy gcloud op 'Playwright Chromium'; do check_row "$tool"; done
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

incomplete=0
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
if "$legacy"; then
  if [[ -d $HOME/.codex/skills ]]; then
    link_skills "$HOME/.codex/skills"
  else
    printf '警告: 既存の ~/.codex/skills がないためスキップしました。\n' >&2
  fi
fi
exit "$incomplete"

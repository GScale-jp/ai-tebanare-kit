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
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
cd "$root"

has() {
  command -v "$1" >/dev/null 2>&1
}

has_chromium() {
  has node && node -e 'const fs = require("fs");
    fs.accessSync(require("./node_modules/playwright").chromium.executablePath(), fs.constants.X_OK);' >/dev/null 2>&1
}

check_row() {
  local tool=$1
  if is_installed "$tool"; then
    printf '%-24s %s\n' "$tool" '確認済み'
  else
    printf '%-24s %s\n' "$tool" '未検出'
  fi
}

has_git() {
  local path
  path=$(command -v git) || return 1
  [[ $path != /usr/bin/git ]] || xcode-select -p >/dev/null 2>&1
}

is_installed() {
  case "$1" in
    git) has_git ;;
    node) has node && has npm && has npx ;;
    'Playwright Chromium') has_chromium ;;
    *) has "$1" ;;
  esac
}

if "$check"; then
  printf '%-24s %s\n' '道具' '点検結果'
  for tool in brew git gh node npm npx codex op 'Playwright Chromium'; do check_row "$tool"; done
  exit 0
fi

[[ $(uname -s) == Darwin ]] || { printf 'このインストーラーはMac用です。\n' >&2; exit 1; }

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

install_formula() {
  has brew || { printf 'Homebrew が必要です。\n' >&2; return 1; }
  brew install "$@"
}

install_codex() {
  has npm || { printf 'npm が必要です。\n' >&2; return 1; }
  npm install -g @openai/codex || return 1
  local npm_prefix
  npm_prefix=$(npm prefix -g) || return 1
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
  npx playwright install chromium
}

install_tool() {
  case "$1" in
    brew) install_brew ;;
    codex) install_codex ;;
    op) install_formula 1password-cli ;;
    'Playwright Chromium') install_chromium ;;
    *) install_formula "$1" ;;
  esac
}

incomplete=0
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

ensure brew Homebrew
ensure git git
ensure gh gh
ensure node Node.js
ensure codex 'Codex CLI'
ensure op '1Password CLI'
ensure 'Playwright Chromium' 'Playwright Chromium'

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

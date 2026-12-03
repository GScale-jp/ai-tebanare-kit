#!/bin/bash
set -euo pipefail
umask 077

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
mode=schedule
# shellcheck source=harness/options.sh
source "$root/harness/options.sh"
directory="${HOME:?HOME を設定してください}/Library/LaunchAgents"
prefix=com.tebanare-kit
domain="gui/$(id -u)"

# Mac は launchd、WSL（Windows の Ubuntu）は Windows のタスク スケジューラー。
# TEBANARE_PLATFORM=wsl は Mac 上で WSL 分岐の --dry-run を確かめるための指定。
if [[ ${TEBANARE_PLATFORM:-} == wsl ]] || is_wsl; then
  platform=wsl
elif [[ $(uname -s) == Darwin ]]; then
  platform=mac
else
  usage_error '定期実行は Mac（launchd）と Windows の WSL2（タスク スケジューラー）に対応しています。'
fi
task_prefix='tebanare-kit-'

xml() {
  # plutilに頼らず、標準出力でそのまま読めるXMLを組み立てる。
  printf '%s' "$1" | sed -e 's/\&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g' -e "s/'/\&apos;/g"
}

plist() {
  local item
  printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' \
    '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
    '<plist version="1.0"><dict>'
  printf '  <key>Label</key><string>%s</string>\n' "$label"
  printf '  <key>ProgramArguments</key><array>\n'
  for item in "${args[@]}"; do printf '    <string>%s</string>\n' "$(xml "$item")"; done
  printf '  </array>\n'
  printf '  <key>WorkingDirectory</key><string>%s</string>\n' "$(xml "$workdir")"
  printf '  <key>EnvironmentVariables</key><dict><key>PATH</key><string>%s</string></dict>\n' "$(xml "$job_path")"
  printf '  <key>StartCalendarInterval</key><dict>\n'
  printf '    <key>Hour</key><integer>%s</integer>\n' "$hour"
  printf '    <key>Minute</key><integer>%s</integer>\n' "$minute"
  if [[ -n $weekday ]]; then printf '    <key>Weekday</key><integer>%s</integer>\n' "$weekday"; fi
  printf '  </dict>\n</dict></plist>\n'
}

# ---- WSL: Windows のタスク スケジューラー（schtasks.exe）----
wsl_task_command() {
  # タスクが実行する1本のコマンド行を組み立てる。パスの特殊文字は %q で逃がす。
  local distro=${WSL_DISTRO_NAME:-Ubuntu} inner item
  inner="export PATH=$(printf '%q' "$job_path"):\$PATH && cd $(printf '%q' "$root") &&"
  inner+=" bash harness/run-fresh.sh"
  for item in "${args[@]:2}"; do inner+=" $(printf '%q' "$item")"; done
  [[ $inner != *\'* && $inner != *\"* ]] || usage_error 'パスに引用符を含む場合は WSL の定期実行に対応していません。'
  printf "wsl.exe -d %s -- bash -lc '%s'" "$distro" "$inner"
}

wsl_add() {
  local weekday_name=(SUN MON TUE WED THU FRI SAT) task_name="$task_prefix$skill" tr schedule=(/SC DAILY)
  [[ -z $weekday ]] || schedule=(/SC WEEKLY /D "${weekday_name[$weekday]}")
  job_path="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin"
  engine_path=$(command -v "$engine" || true)
  if [[ $engine_path == /* ]]; then job_path="${engine_path%/*}:$job_path"; fi
  args=(/bin/bash "$root/harness/run-fresh.sh" "$skill" --engine "$engine" --sandbox "$sandbox" --workdir "$workdir")
  [[ -z $model ]] || args+=(--model "$model")
  tr=$(wsl_task_command)
  if "$dry_run"; then
    printf 'schtasks.exe /Create /TN %s %s /ST %s /TR "%s"\n' "$task_name" "${schedule[*]}" "$time" "$tr"
    return 0
  fi
  has_schtasks || usage_error 'schtasks.exe が見つかりません。WSL2 の Ubuntu で実行しているか確認してください。'
  [[ $engine_path == /* ]] || usage_error "端末で $engine の実行ファイルが見つかりません。"
  if schtasks.exe /Query /TN "$task_name" >/dev/null 2>&1; then
    usage_error '同名のタスクがあります。list で確認し、更新する場合は remove してから追加してください。'
  fi
  schtasks.exe /Create /TN "$task_name" "${schedule[@]}" /ST "$time" /TR "$tr" >/dev/null
  printf '登録しました: %s\n' "$task_name"
  printf 'PC が眠っている間は時刻どおりに動きません（起きた後にまとめて動くことがあります）。止めたくないときは README の「スリープで止めないには」を見てください。\n' >&2
}

has_schtasks() {
  command -v schtasks.exe >/dev/null 2>&1
}

wsl_list() {
  has_schtasks || usage_error 'schtasks.exe が見つかりません。WSL2 の Ubuntu で実行しているか確認してください。'
  # CSV: タスク名, 次回の実行時刻, 状態
  schtasks.exe /Query /FO CSV /NH | tr -d '\r' | awk -F'","' -v p="$task_prefix" '
    { name = $1; sub(/^"/, "", name); sub(/^\\/, "", name) }
    index(name, p) == 1 { st = $3; sub(/"$/, "", st); printf "%s %s\n  次回: %s\n", name, st, $2 }'
}

wsl_remove() {
  local task_name="$task_prefix$1"
  has_schtasks || usage_error 'schtasks.exe が見つかりません。WSL2 の Ubuntu で実行しているか確認してください。'
  schtasks.exe /Query /TN "$task_name" >/dev/null 2>&1 || usage_error 'このキットのタスクが見つかりません。'
  schtasks.exe /Delete /TN "$task_name" /F >/dev/null
  printf '解除しました: %s\n' "$task_name"
}

case "${1:-}" in
  add)
    [[ $# -ge 3 ]] || usage_error '使い方: schedule.sh add <スキル> <HH:MM> [起動オプション] [--weekday 0..6] [--dry-run]'
    skill=$2
    time=$3
    shift 3
    check_skill "$skill"
    [[ $time =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] || usage_error '時刻は 00:00 から 23:59 の形式で指定してください。'
    hour=$((10#${time%:*}))
    minute=$((10#${time#*:}))
    parse_options "$@"
    if [[ $platform == wsl ]]; then wsl_add; exit 0; fi
    label="$prefix.$skill"
    file="$directory/$label.plist"
    job_path="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    engine_path=$(command -v "$engine" || true)
    if [[ $engine_path == /* ]]; then job_path="${engine_path%/*}:$job_path"; fi
    args=(/bin/bash "$root/harness/run-fresh.sh" "$skill" --engine "$engine" --sandbox "$sandbox" --workdir "$workdir")
    [[ -z $model ]] || args+=(--model "$model")
    if "$dry_run"; then plist; exit 0; fi
    [[ $engine_path == /* ]] || usage_error "端末で $engine の実行ファイルが見つかりません。"
    [[ ! -e $file && ! -L $file ]] || usage_error '同名の設定があります。list で確認し、更新する場合は remove してから追加してください。'
    mkdir -p "$directory"
    temp=$(mktemp "$directory/.${label}.XXXXXXXX")
    trap 'rm -f "$temp"' EXIT
    plist > "$temp"
    plutil -lint "$temp" >/dev/null
    if ! ln "$temp" "$file"; then exit 1; fi
    if ! launchctl bootstrap "$domain" "$file"; then
      rm -- "$file"
      exit 1
    fi
    printf '登録しました: %s\n' "$label"
    printf 'PC が眠っている間は時刻どおりに動きません（起きた後にまとめて動くことがあります）。止めたくないときは README の「スリープで止めないには」を見てください。\n' >&2
    ;;
  list)
    [[ $# -eq 1 ]] || usage_error '使い方: schedule.sh list'
    if [[ $platform == wsl ]]; then wsl_list; exit 0; fi
    for file in "$directory"/"$prefix".*.plist; do
      [[ -f $file && ! -L $file ]] || continue
      label=${file##*/}
      label=${label%.plist}
      status='停止中'
      if launchctl print "$domain/$label" >/dev/null 2>&1; then status='登録中'; fi
      printf '%s %s\n' "$label" "$status"
      plutil -extract StartCalendarInterval xml1 -o - "$file" | sed -n '/<key>/p; /<integer>/p'
    done
    ;;
  remove)
    [[ $# -eq 2 ]] || usage_error '使い方: schedule.sh remove <スキル>'
    check_skill "$2"
    if [[ $platform == wsl ]]; then wsl_remove "$2"; exit 0; fi
    label="$prefix.$2"
    file="$directory/$label.plist"
    [[ -f $file && ! -L $file ]] || usage_error 'このキットの通常ファイルが見つかりません。'
    [[ $(plutil -extract Label raw -o - "$file") == "$label" ]] || usage_error '設定内の名前が一致しないため削除を中止しました。'
    if launchctl print "$domain/$label" >/dev/null 2>&1; then launchctl bootout "$domain/$label"; fi
    rm -- "$file"
    printf '解除しました: %s\n' "$label"
    ;;
  *) usage_error '使い方: schedule.sh add | list | remove' ;;
esac

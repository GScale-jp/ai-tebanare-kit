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
    ;;
  list)
    [[ $# -eq 1 ]] || usage_error '使い方: schedule.sh list'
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

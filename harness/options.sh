#!/bin/bash
# run-fresh.sh と schedule.sh が共通で読む起動設定。
# shellcheck disable=SC2034,SC2154

usage_error() {
  printf '%s\n' "$1" >&2
  exit 2
}

is_wsl() {
  [[ $(uname -s) == Linux ]] && { [[ -n ${WSL_DISTRO_NAME:-} ]] || grep -qi microsoft /proc/version 2>/dev/null; }
}

check_skill() {
  [[ $1 =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] && [[ -f $root/skills/$1/SKILL.md ]] ||
    usage_error 'キット内のスキル名を指定してください。'
}

parse_options() {
  engine=codex
  model=
  workdir=$root
  sandbox=workspace-write
  weekday=
  dry_run=false
  sample=false
  workdir_set=false
  while (( $# )); do
    case "$1" in
      --engine|--model|--workdir|--sandbox|--weekday)
        [[ $# -ge 2 && -n $2 && $2 != --* ]] || usage_error "$1 に値が必要です。"
        case "$1" in
          --engine) engine=$2 ;;
          --model) model=$2 ;;
          --workdir) workdir=$2; workdir_set=true ;;
          --sandbox) sandbox=$2 ;;
          --weekday)
            [[ $mode == schedule && $2 =~ ^[0-6]$ ]] || usage_error '--weekday は add で 0（日曜）から6（土曜）を指定します。'
            weekday=$2
            ;;
        esac
        shift 2
        ;;
      --dry-run)
        [[ $mode == schedule ]] || usage_error '--dry-run は schedule.sh add 専用です。'
        dry_run=true
        shift
        ;;
      --sample)
        [[ $mode == run ]] || usage_error '--sample は run-fresh.sh 専用です。'
        sample=true
        shift
        ;;
      *) usage_error "不明な指定: $1" ;;
    esac
  done
  case "$engine" in codex|claude|agy) ;; *) usage_error '--engine は codex・claude・agy（Antigravity）のいずれかです。' ;; esac
  case "$sandbox" in read-only|workspace-write) ;; *) usage_error '--sandbox は read-only または workspace-write です。' ;; esac
  if "$sample" && ! "$workdir_set"; then
    mkdir -p "$workdir/work/sample/$skill" || usage_error "サンプルの作業場所 work/sample/$skill を作れません。work という名前のファイルが残っていないか確かめてください。"
    workdir=$workdir/work/sample/$skill
  fi
  workdir=$(cd -- "$workdir" && pwd -P) || usage_error '作業ディレクトリを開けません。'
}

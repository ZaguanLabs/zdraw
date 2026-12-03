#!/usr/bin/env zsh
emulate -R zsh
typeset report_fd=$1 control_fd=$2 variant=$3
shift 3
typeset root=${0:A:h:h} ack
source "$root/lib/zdraw-screen.zsh" || exit 1
print -ru "$report_fd" -- baseline
read -ru "$control_fd" ack

if [[ $variant == contract ]]; then
  module_path=("$root/.build/modules")
  zmodload zdraw || exit 1
  source "$root/lib/zdraw-inline-values.zsh" || exit 1
  typeset -a reply baseline
  typeset -A before after
  zdraw init || exit 1
  {
    zdraw addwin note 5 18 2 4 || exit 1
    zdraw-inline-values note 1 1 2 7 b -- '' 'Run' a '界' b 'é' || exit 1
    [[ "${(j: :)reply}" == 'a 1 5 2 b 2 1 1' ]] || exit 1
    zdraw-inline-values-hit 1 6 "${reply[@]}" && [[ $REPLY == a ]] || exit 1
    zdraw-inline-values-hit 1 7 "${reply[@]}" && exit 1
    [[ -z $REPLY ]] || exit 1
    baseline=("${reply[@]}")
    zdraw snapshot note before || exit 1
    for bad in duplicate focus height text style geometry; do
      case $bad in
        duplicate) args=(1 1 2 7 a -- a ok a no) ;;
        focus) args=(1 1 2 7 missing -- a ok) ;;
        height) args=(1 1 1 2 a -- a ok b no) ;;
        text) args=(1 1 2 7 a -- a ok b $'\n') ;;
        style) args=(1 1 2 7 a typo -- a ok) ;;
        geometry) args=(1 '1+1' 2 7 a -- a ok) ;;
      esac
      zdraw-inline-values note "${args[@]}" && exit 1
      [[ "${(j: :)reply}" == "${(j: :)baseline}" ]] || exit 1
    done
    zdraw snapshot note after || exit 1
    [[ ${(kv)before} == ${(kv)after} ]] || exit 1
    zdraw-inline-values note 1 1 2 7 '' -- || exit 1
    (( ${#reply}==0 )) || exit 1
    zdraw snapshot note after || exit 1
    [[ $after[1,5,text] == ' ' && $after[2,1,text] == ' ' ]] || exit 1
  } always {
    zdraw end
  }
else
  function zdraw {
    builtin zdraw "$@" || return
    if [[ $1 == refresh ]]; then
      local -A cells
      local text='' REPLY
      local -i y x
      builtin zdraw snapshot stdscr cells || return
      for (( y=0; y<cells[rows]; y++ )); do
        for (( x=0; x<cells[columns]; x++ )); do text+=$cells[$y,$x,text]; done
        text+=$'\n'
      done
      _zdraw_screen_hex "$text" || return
      print -ru "$report_fd" -- "frame $REPLY"
      read -ru "$control_fd" ack
    fi
    return 0
  }
  case $variant in
    calendar) source "$root/examples/retention-calendar.zsh" --mouse || exit 1 ;;
    score) source "$root/examples/rhythm-score.zsh" --mouse || exit 1 ;;
    mono) source "$root/examples/retention-calendar.zsh" || exit 1 ;;
  esac
fi
print -ru "$report_fd" -- done

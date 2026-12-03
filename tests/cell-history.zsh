#!/usr/bin/env zsh
emulate -R zsh
typeset report_fd=$1 control_fd=$2
shift 3
source "${0:A:h:h}/lib/zdraw-screen.zsh" || exit 1
function zdraw {
  builtin zdraw "$@" || return
  case $1 in
    refresh)
      local -A cells
      local -i y x
      local text='' REPLY ack
      builtin zdraw snapshot stdscr cells || return
      for (( y=0; y<cells[rows]; y++ )); do
        for (( x=0; x<cells[columns]; x++ )); do text+=$cells[$y,$x,text]; done
        text+=$'\n'
      done
      _zdraw_screen_hex "$text" || return
      print -ru "$report_fd" -- "frame $REPLY"
      read -ru "$control_fd" ack ;;
    end) print -ru "$report_fd" -- done ;;
  esac
}
print -ru "$report_fd" -- baseline
read -ru "$control_fd" ack
source "${0:A:h:h}/examples/cell-history.zsh"

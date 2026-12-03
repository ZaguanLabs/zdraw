#!/usr/bin/env zsh
emulate -R zsh
typeset report_fd=$1 control_fd=$2 variant=$3
shift 3
typeset example_file=${0:A:h:h}/examples/pipeline-inspector.zsh
source "${0:A:h:h}/lib/zdraw-screen.zsh" || exit 1
function zdraw {
  builtin zdraw "$@" || return
  if [[ $1 == refresh ]]; then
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
    read -ru "$control_fd" ack
  fi
}
print -ru "$report_fd" -- baseline
read -ru "$control_fd" ack
if [[ $variant == pick ]]; then
  typeset word
  word=$(source "$example_file" --pick) || exit 1
  _zdraw_screen_hex "$word" || exit 1
  print -ru "$report_fd" -- "word $REPLY"
elif [[ $variant == cancel ]]; then
  typeset word
  word=$(source "$example_file" --pick)
  [[ $? == 1 && -z $word ]] || exit 1
else
  source "$example_file" || exit 1
fi
print -ru "$report_fd" -- done

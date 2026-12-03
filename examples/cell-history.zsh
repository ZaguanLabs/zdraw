#!/usr/bin/env zsh
# Inspect the logical readback of the bundled form recording.
emulate -R zsh
setopt multibyte
if (( $# )); then
  print -ru2 -- "Usage: ${0:t} (opens the bundled form recording)"
  exit 2
fi
typeset root=${0:A:h:h}
module_path=("$root/.build/modules")
zmodload zdraw || exit 1
typeset -A screen_rows labels inputs event probe
typeset -a comparison fields size
typeset data line
zdraw textinfo probe '界' || exit 1
if (( probe[total_width] != 2 )); then
  print -ru2 -- 'The form recording requires a UTF-8 locale with wide text.'
  exit 1
fi
data=$(python3 "$root/scripts/cell_history.py") || exit 1
typeset -i last=0 frame_width=0 frame_height=0
for line in "${(@f)data}"; do
  fields=("${(@ps:\t:)line}")
  case $fields[1] in
    compare) comparison+=("$fields[2]") ;;
    step) last=$fields[2]; labels[$last]=$fields[3]; inputs[$last]=$fields[4] ;;
    row)
      screen_rows[$fields[2],$fields[3]]=$fields[4]
      (( frame_width < ${#fields[4]} )) && frame_width=${#fields[4]}
      (( frame_height <= fields[3] )) && frame_height=$((fields[3]+1)) ;;
  esac
done
unset data
# Start on the name in the last presented frame. Keep the recorded coordinate
# through both kinds of resize, including frames where it is outside the form.
typeset -i step=$((last-1)) cy=4 cx=3 rows cols compare=0 scroll=1
typeset pane=frame glyph key marker=$'\x1f'
cell-at() {
  local data_row=${screen_rows[$1,$cy]-}
  local -i index=$((cx+1))
  while (( index>1 )) && [[ $data_row[$index] == $marker ]]; do (( index-- )); done
  glyph=$data_row[$index]
}
jump-change() {
  local -i i=$((step+$1))
  local here
  while (( i>=0 && i<=last )); do
    cell-at "$i"; here=$glyph
    if (( i==0 )); then step=0; break; fi
    cell-at "$((i-1))"
    if [[ $here != "$glyph" ]]; then step=$i; break; fi
    (( i+=$1 ))
  done
}
draw-frame() {
  local -i width=$1 height=$2 y start end
  local -i top=$((cy-height+1)) left=$((cx-width+2))
  local raw shown
  (( top>frame_height-height )) && top=$((frame_height-height))
  (( left>frame_width-width )) && left=$((frame_width-width))
  (( top<0 )) && top=0
  (( left<0 )) && left=0
  for (( y=0; y<height; y++ )); do
    raw=${screen_rows[$step,$((top+y))]-}
    [[ -n $raw ]] || continue
    start=$((left+1))
    shown=${raw[$start,-1]}
    [[ $shown[1] == $marker ]] && shown=" ${shown[2,-1]}"
    zdraw spansclip stdscr "$((y+3))" 0 "$width" '' "${shown//$marker/}" || return
    if (( top+y==cy && cx<${#raw} )); then
      start=$((cx+1))
      [[ $raw[$start] == $marker ]] && (( start-- ))
      end=$start
      [[ $raw[$((end+1))] == $marker ]] && (( end++ ))
      zdraw spansclip stdscr "$((y+3))" "$((start-left-1))" "$((end-start+1))" reverse "$raw[$start]" || return
    fi
  done
  if [[ -z ${screen_rows[$step,0]-} ]]; then
    zdraw spansclip stdscr 3 0 "$width" '' 'Recipe exited' || return
  fi
  return 0
}
draw-history() {
  local -i x=$1 width=$2 height=$3 i
  local -i first=$((step-height/2))
  (( first+height>last+1 )) && first=$((last+1-height))
  (( first<0 )) && first=0
  local style prefix value
  for (( i=first; i<=last && i<first+height; i++ )); do
    style='' prefix=' '
    (( i==step )) && { style=reverse; prefix='>'; }
    cell-at "$i"
    value=$glyph
    [[ -z $value ]] && value='outside'
    [[ $value == ' ' ]] && value='space'
    zdraw spansclip stdscr "$((3+i-first))" "$x" 14 "$style" "$prefix ${(l:2:)i}  $value" || return
    zdraw spansclip stdscr "$((3+i-first))" "$((x+14))" "$((width-14))" "$style" "$labels[$i]" || return
  done
  return 0
}
draw-view() {
  zdraw position stdscr size || return
  rows=$size[5] cols=$size[6]
  zdraw clear stdscr || return
  if (( rows<8 || cols<32 )); then
    zdraw spansclip stdscr 0 0 "$cols" bold 'Resize to 32 x 8 or q to quit' || return
  elif (( compare )); then
    zdraw spansclip stdscr 0 0 "$cols" bold 'FORM / Local replay comparison' || return
    local -i i max_scroll=$((${#comparison}-rows+4))
    (( scroll>max_scroll )) && scroll=$max_scroll
    (( scroll<1 )) && scroll=1
    for (( i=scroll; i<=${#comparison} && i<scroll+rows-3; i++ )); do
      zdraw spansclip stdscr "$((2+i-scroll))" 0 "$cols" '' "$comparison[$i]" || return
    done
    zdraw spansclip stdscr "$((rows-1))" 0 "$cols" '' 'j/k scroll   c back   q quit' || return
  else
    local -i height=$((rows-6)) wide=$((cols>=72)) split=$((frame_width+2))
    local value
    cell-at "$step"; value=$glyph
    [[ -z $value ]] && value='outside'
    [[ $value == ' ' ]] && value='space'
    zdraw spansclip stdscr 0 0 "$cols" bold "Step $step/$last  $labels[$step]" || return
    zdraw spansclip stdscr 1 0 "$cols" '' "Input $inputs[$step]   Cell $cy,$cx  $value" || return
    if (( wide )) || [[ $pane == frame ]]; then
      zdraw spansclip stdscr 2 0 "$cols" underline 'Recorded form' || return
      draw-frame "$((wide ? frame_width : cols))" "$height" || return
    fi
    if (( wide )) || [[ $pane == history ]]; then
      (( wide )) || split=0
      zdraw spansclip stdscr 2 "$split" "$((cols-split))" underline 'Step  Cell    Event' || return
      draw-history "$split" "$((cols-split))" "$height" || return
    fi
    local navigation='c compare   q quit'
    (( wide )) || navigation="Tab view   $navigation"
    zdraw spansclip stdscr "$((rows-2))" 0 "$cols" '' 'hjkl cell   ,/. step  [/] change' || return
    zdraw spansclip stdscr "$((rows-1))" 0 "$cols" '' "$navigation" || return
  fi
  zdraw move stdscr "$((rows-1))" "$((cols-1))" || return
  zdraw refresh stdscr
}
zdraw init || exit 1
{
  while true; do
    draw-view || exit 1
    zdraw event stdscr event || exit 1
    case $event[type] in
      resize) zdraw resize "$event[rows]" "$event[columns]" nosave || exit 1; continue ;;
      key) case $event[key] in
             LEFT) key=h ;; RIGHT) key=l ;; UP) key=k ;; DOWN) key=j ;; *) continue ;;
           esac ;;
      character) key=$event[text] ;;
      *) continue ;;
    esac
    case $key in
      q|$'\e') break ;;
      c) (( compare=!compare )); scroll=1; continue ;;
    esac
    if (( compare )); then
      case $key in
        j) (( scroll<${#comparison}-rows+4 )) && (( scroll++ )) ;;
        k) (( scroll>1 )) && (( scroll-- )) ;;
      esac
      continue
    fi
    case $key in
      ',') (( step>0 )) && (( step-- )) ;;
      '.') (( step<last )) && (( step++ )) ;;
      '[') jump-change -1 ;; ']') jump-change 1 ;;
      h) (( cx>0 )) && (( cx-- )) ;; l) (( cx<frame_width-1 )) && (( cx++ )) ;;
      k) (( cy>0 )) && (( cy-- )) ;; j) (( cy<frame_height-1 )) && (( cy++ )) ;;
      $'\t') if [[ $pane == frame ]]; then pane=history; else pane=frame; fi ;;
    esac
  done
} always {
  zdraw end
}

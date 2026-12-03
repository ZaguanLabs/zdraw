#!/usr/bin/env zsh
# A release manifest with cooperating stages and stable source record IDs.
emulate -R zsh
typeset root=${0:A:h:h} mode=${1:-view}
if (( $# > 1 )) || [[ $mode != (view|--trace|--pick) ]]; then
  print -ru2 -- "Usage: ${0:t} [--trace | --pick]"
  exit 2
fi

# Discovery order determines which record wins a normalized-name collision.
typeset -a inventory=(
  './Guide/quick-start.md' './Guide/Quick Start.md' './README.md'
  "./Notes/What's New [v2].md" './Guide/quick-start.md~' './bin/release'
  './draft/overview.md' "./notes/What's-New-[v2].md" './guide/index.md~'
  './assets/theme.css' './LICENSE' './examples/hello.zsh'
)
typeset -a discovered normalized decision reasons all_ids dropped_ids manifest_ids
typeset -A collision_owner
discover-records() {
  local original
  for original in "${inventory[@]}"; do
    discovered+=("$original")
    all_ids+=("${#discovered}")
  done
}
normalize-records() {
  local LC_ALL=C dest id
  for id in "${all_ids[@]}"; do
    dest=${discovered[$id]#./}
    dest=${(L)dest}
    normalized[$id]=${dest// /-}
  done
}
filter-records() {
  local -A first_owner
  local dest id
  for id in "${all_ids[@]}"; do
    dest=$normalized[$id]
    if [[ $dest == *'~' ]]; then
      reasons[$id]='Backup suffix (~)'
    elif (( ${+first_owner[$dest]} )); then
      collision_owner[$id]=$first_owner[$dest]
      reasons[$id]="Name already kept by #$first_owner[$dest]"
    else
      first_owner[$dest]=$id
      manifest_ids+=("$id")
      decision[$id]=kept
      reasons[$id]='First eligible name'
      continue
    fi
    decision[$id]=dropped
    dropped_ids+=("$id")
  done
}
discover-records
normalize-records
filter-records
if [[ $mode == --trace ]]; then
  # The bundled inventory contains no tab or newline in a path.
  print -r -- $'id\tdiscover\tnormalize\tdecision\treason\toutput'
  for id in "${all_ids[@]}"; do
    output=''
    [[ $decision[$id] == kept ]] && output=$normalized[$id]
    print -r -- "$id"$'\t'"$discovered[$id]"$'\t'"$normalized[$id]"$'\t'"$decision[$id]"$'\t'"$reasons[$id]"$'\t'"$output"
  done
  exit 0
fi

module_path=("$root/.build/modules")
zmodload zdraw || exit 1
source "$root/lib/zdraw-ui.zsh" || exit 1
typeset -A zdraw_ui_theme zdraw_ui_style event
typeset -a size ids=("${all_ids[@]}") stages=(Discover Normalize Filter)
typeset -i selected=2 stage=1 rows cols
typeset group=all pane=detail picked=''
toggle-group() {
  local -i id=$ids[$selected]
  if [[ $group == all ]]; then
    group=dropped
    ids=("${dropped_ids[@]}")
  else
    group=all
    ids=("${all_ids[@]}")
  fi
  selected=${ids[(i)$id]}
  (( selected<=${#ids} )) || selected=1
}
draw-records() {
  local -i width=$1 height=$2 i id
  local -i first=$((selected-(height-1)/2))
  (( first>${#ids}-height+1 )) && first=$((${#ids}-height+1))
  (( first<1 )) && first=1
  local name mark title="All source records"
  [[ $group == dropped ]] && title='Dropped records'
  zdraw-label stdscr 3 0 "$width" "$title (${#ids})" normal fg=accent bold || return
  local -a style
  for (( i=first; i<=${#ids} && i<first+height; i++ )); do
    id=$ids[$i]
    name=$discovered[$id]
    mark=' '
    style=(bg=canvas)
    if (( i==selected )); then mark='>'; style=(reverse bold); fi
    zdraw-label stdscr "$((4+i-first))" 0 "$width" "$mark ${(l:2:)id}  $name" normal "${style[@]}" || return
  done
  return 0
}
draw-detail() {
  local -i x=$1 width=$2 id=$ids[$selected]
  local before after rule
  case $stage in
    1) before="Inventory entry #$id"; after=$discovered[$id]; rule='Assign ID in discovery order' ;;
    2) before=$discovered[$id]; after=$normalized[$id]; rule='Strip ./, lowercase, spaces to -' ;;
    3) before=$normalized[$id]; after=$normalized[$id]; rule=$reasons[$id]
       [[ $decision[$id] == dropped ]] && after='(no manifest entry)' ;;
  esac
  local title="Record #$id / $stages[$stage]"
  (( stage==3 )) && title+=" / $decision[$id]"
  zdraw-label stdscr 3 "$x" "$width" "$title" normal bold fg=accent || return
  if (( cols<72 && stage==3 )); then
    zdraw-label stdscr 4 "$x" "$width" "$discovered[$id]" normal bg=canvas || return
  fi
  zdraw-label stdscr 5 "$x" "$width" 'IN' normal fg=muted bg=canvas || return
  zdraw-label stdscr 6 "$x" "$width" "$before" normal bg=canvas || return
  zdraw-label stdscr 8 "$x" "$width" 'OUT' normal fg=muted bg=canvas || return
  zdraw-label stdscr 9 "$x" "$width" "$after" normal bold bg=canvas || return
  zdraw-label stdscr 11 "$x" "$width" "$rule" normal bg=canvas
}
draw-inspector() {
  zdraw position stdscr size || return
  rows=$size[5] cols=$size[6]
  zdraw fill stdscr 0 0 "$rows" "$cols" "$zdraw_ui_style[style]" ' ' || return
  if (( rows<15 || cols<34 )); then
    zdraw spansclip stdscr 0 0 "$cols" bold 'Resize to 34 x 15 or q to quit' || return
  else
    local -i i x=0 width split=$((cols/2))
    local -a style
    zdraw-label stdscr 0 0 "$cols" "Release manifest   ${#all_ids} in / ${#manifest_ids} out" normal bold || return
    for i in 1 2 3; do
      width=$((${#stages[$i]}+3))
      style=(fg=muted bg=canvas)
      (( i==stage )) && style=(reverse bold)
      zdraw-label stdscr 1 "$x" "$width" " $stages[$i] " normal "${style[@]}" || return
      (( x+=width ))
    done
    if (( cols>=72 )); then
      draw-records "$((split-1))" "$((rows-6))" || return
      draw-detail "$split" "$((cols-split))" || return
    elif [[ $pane == detail ]]; then
      draw-detail 0 "$cols" || return
    else
      draw-records "$cols" "$((rows-6))" || return
    fi
    local nav='j/k record  h/l stage'
    (( cols<72 )) && nav+='  Tab view'
    local scope='d dropped'
    [[ $group == dropped ]] && scope='d all'
    if (( stage==3 && ${+collision_owner[$ids[$selected]]} )); then scope+='  w owner'; fi
    [[ $mode == --pick ]] && scope+='  Enter pick'
    (( cols < ${#scope}+8 )) && scope=${scope/Enter pick/Enter}
    zdraw-label stdscr "$((rows-2))" 0 "$cols" "$nav" normal bg=canvas || return
    zdraw-label stdscr "$((rows-1))" 0 "$cols" "$scope  q quit" normal bg=canvas || return
  fi
  zdraw move stdscr "$((rows-1))" "$((cols-1))" || return
  zdraw refresh stdscr
}
inspect-manifest() {
  local key winner profile=mono
  local -A colors
  zdraw init || return 1
  {
    zdraw colorinfo colors || return 1
    if [[ -z ${NO_COLOR:-} ]]; then
      (( colors[colors]>=8 && colors[colors]<=256 )) && profile=16
      (( colors[colors]==256 )) && profile=256
    fi
    zdraw-ui-theme dark "$profile" || return 1
    zdraw-ui-style normal bg=canvas || return 1
    while true; do
      draw-inspector || return 1
      zdraw event stdscr event || return 1
      case $event[type] in
        resize) zdraw resize "$event[rows]" "$event[columns]" nosave || return 1; continue ;;
        key) key=$event[key] ;;
        character) key=$event[text] ;;
        *) continue ;;
      esac
      case $key in
        q|$'\e') break ;;
        h|LEFT) (( stage>1 )) && (( stage-- )) ;;
        l|RIGHT) (( stage<3 )) && (( stage++ )) ;;
        k|UP) (( selected>1 )) && (( selected-- )) ;;
        j|DOWN) (( selected<${#ids} )) && (( selected++ )) ;;
        d) toggle-group ;;
        w) winner=${collision_owner[$ids[$selected]]-}
           if [[ $stage == 3 && -n $winner ]]; then
             group=all ids=("${all_ids[@]}") selected=$winner
           fi ;;
        $'\t') if [[ $pane == detail ]]; then pane=list; else pane=detail; fi ;;
        $'\r'|$'\n'|ENTER)
          if [[ $mode == --pick ]]; then picked=$discovered[$ids[$selected]]; break; fi ;;
      esac
    done
  } always {
    zdraw end || return 1
  }
  return 0
}

if [[ $mode == --pick ]]; then
  # Keep curses on the controlling terminal and reserve stdout for one word.
  inspect-manifest </dev/tty >/dev/tty || exit 1
  [[ -n $picked ]] || exit 1
  print -r -- "${(qqqq)picked}"
else
  inspect-manifest
fi

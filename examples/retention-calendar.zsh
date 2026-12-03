#!/usr/bin/env zsh
# One synthetic snapshot on each day of June 2026, ending on June 30.
emulate -R zsh
typeset root=${0:A:h:h}
module_path=("$root/.build/modules")
zmodload zdraw || exit 1
source "$root/lib/zdraw-inline-values.zsh" || exit 1

typeset -a flags reply hits size opts
if (( $# )); then
  [[ $# == 1 && $1 == --mouse ]] || { print -ru2 -- 'Usage: retention-calendar.zsh [--mouse]'; exit 2; }
  (( ${zdraw_features[(Ie)mouse]} )) && flags=(mouse)
fi
typeset -A event colors zdraw_ui_theme zdraw_ui_style ink
typeset -i days=7 saved=7 rows cols grid_x grid_y=6 stride
typeset focus=days key profile=mono role REPLY

calendar-draw() {
  local -i day x y cut=$((31-days)) delta=$((days-saved))
  local mark style value="$days days" id='' nav change legend='. expire   > cutoff   + keep'
  (( days==1 )) && value='1 day'
  zdraw position stdscr size || return
  rows=$size[5] cols=$size[6]
  hits=()
  zdraw fill stdscr 0 0 "$rows" "$cols" "$ink[body]" ' ' || return
  if (( rows<16 || cols<34 )); then
    zdraw spansclip stdscr 0 0 "$cols" "$ink[body]" 'Resize to 34 x 16 or q to quit' || return
  else
    grid_x=2 stride=4
    (( cols>=70 )) && stride=5
    zdraw spans stdscr 0 1 "$ink[title]" 'Backup retention' "$ink[muted]" '   /   June 2026' || return
    [[ $focus == days ]] && id=days
    zdraw-inline-values stdscr 2 1 2 "$((cols-2))" "$id" fg=text bg=canvas key:fg=accent -- \
      '' 'Keep daily backups' '' 'from the last' days "$value" || return
    hits=("${reply[@]}")
    local -a weekdays=(Mo Tu We Th Fr Sa Su)
    for (( day=1; day<=7; ++day )); do
      x=$((grid_x+(day-1)*stride))
      zdraw spans stdscr "$((grid_y-1))" "$x" "$ink[muted]" " $weekdays[$day]" || return
    done
    for (( day=1; day<=30; ++day )); do
      x=$((grid_x+(day-1)%7*stride)) y=$((grid_y+(day-1)/7))
      if (( day==cut )); then
        mark='>' style=$ink[edge]
        [[ $focus == calendar ]] && style=$ink[focus]
      elif (( day>=cut && day<31-saved )); then mark='*' style=$ink[kept]
      elif (( day<cut && day>=31-saved )); then mark='-' style=$ink[removed]
      elif (( day>cut )); then mark='+' style=$ink[kept]
      else mark='.' style=$ink[muted]; fi
      zdraw spans stdscr "$y" "$x" "$style" "$mark${(l:2::0:)day}" || return
    done
    (( delta>0 )) && legend='. out  * add   > cutoff  + keep'
    (( delta<0 )) && legend='. out  - drop  > cutoff  + keep'
    zdraw spans stdscr 11 1 "$ink[muted]" "$legend" || return
    if (( delta>0 )); then change="$delta more kept"
    elif (( delta<0 )); then change="$((-delta)) more expire"
    else change='Matches saved policy'; fi
    if (( cols>=70 )); then
      x=40
      zdraw spans stdscr 5 "$x" "$ink[title]" 'Policy preview' || return
      zdraw spans stdscr 7 "$x" "$ink[body]" "Keep from June $cut" || return
      zdraw spans stdscr 8 "$x" "$ink[kept]" "$days kept" "$ink[muted]" "  /  $((30-days)) expire" || return
      zdraw spans stdscr 10 "$x" "$ink[body]" "$change" || return
      zdraw spans stdscr 11 "$x" "$ink[muted]" "Saved cutoff: June $((31-saved))" || return
    else
      zdraw spans stdscr 12 1 "$ink[kept]" "$days kept" "$ink[muted]" " / $((30-days)) expire   Saved: ${saved}d" || return
      zdraw spans stdscr 13 1 "$ink[body]" "$change" || return
    fi
    nav='h/l days   Tab calendar'
    [[ $focus == calendar ]] && nav='h/l day   k/j week   Tab sentence'
    zdraw spansclip stdscr "$((rows-2))" 1 "$((cols-1))" "$ink[muted]" "$nav" || return
    zdraw spansclip stdscr "$((rows-1))" 1 "$((cols-1))" "$ink[body]" 'Enter save   Esc revert   q quit' || return
  fi
  zdraw move stdscr "$((rows-1))" "$((cols-1))" || return
  zdraw refresh stdscr
}

zdraw init || exit 1
{
  zdraw colorinfo colors || exit 1
  if [[ -z ${NO_COLOR:-} ]] && (( colors[color_started] )); then
    (( colors[colors]>=8 && colors[colors]<=256 )) && profile=16
    (( colors[colors]==256 )) && profile=256
  fi
  zdraw-ui-theme dark "$profile" || exit 1
  for role in body muted kept removed edge focus title; do
    case $role in
      body) opts=(fg=text) ;; muted) opts=(fg=muted) ;; kept) opts=(fg=accent) ;;
      removed) opts=(fg=error) ;;
      edge) opts=(fg=accent bold underline) ;; focus) opts=(fg=accent bold reverse) ;;
      title) opts=(fg=text bold) ;;
    esac
    zdraw-ui-style normal bg=canvas "${opts[@]}" || exit 1
    ink[$role]=$zdraw_ui_style[style]
  done
  while true; do
    calendar-draw || exit 1
    zdraw event stdscr event "${flags[@]}" || exit 1
    case $event[type] in
      resize) zdraw resize "$event[rows]" "$event[columns]" nosave || exit 1; continue ;;
      key) key=$event[key] ;;
      character) key=$event[text] ;;
      mouse)
        (( rows>=16 && cols>=34 )) || continue
        [[ " $event[buttons] " == *' CLICKED1 '* || " $event[buttons] " == *' PRESSED1 '* ]] || continue
        if zdraw-inline-values-hit "$event[y]" "$event[x]" "${hits[@]}"; then
          focus=$REPLY
        elif (( event[y]>=grid_y && event[y]<grid_y+5 && event[x]>=grid_x &&
                event[x]<grid_x+7*stride && (event[x]-grid_x)%stride<3 )); then
          day=$((1+(event[y]-grid_y)*7+(event[x]-grid_x)/stride))
          if (( day<=30 )); then focus=calendar days=$((31-day)); fi
        fi
        continue ;;
      *) continue ;;
    esac
    [[ $key == q ]] && break
    (( rows>=16 && cols>=34 )) || continue
    case $key in
      $'\t') if [[ $focus == days ]]; then focus=calendar; else focus=days; fi ;;
      h|LEFT) if [[ $focus == days ]]; then (( --days )); else (( ++days )); fi ;;
      l|RIGHT) if [[ $focus == days ]]; then (( ++days )); else (( --days )); fi ;;
      k|UP) [[ $focus == calendar ]] && (( days+=7 )) ;;
      j|DOWN) [[ $focus == calendar ]] && (( days-=7 )) ;;
      $'\r'|$'\n'|ENTER) saved=$days ;;
      $'\e') days=$saved ;;
    esac
    (( days<1 )) && days=1
    (( days>30 )) && days=30
  done
} always {
  zdraw end
}

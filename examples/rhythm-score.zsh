#!/usr/bin/env zsh
# Exploratory score editor. One mark denotes a beat in which a voice fires.
emulate -R zsh
typeset root=${0:A:h:h}
module_path=("$root/.build/modules")
zmodload zdraw || exit 1
source "$root/lib/zdraw-inline-values.zsh" || exit 1
typeset -a voices=(Kick Clap Bell) periods=(4 4 3) offsets=(0 2 0)
typeset -a saved_periods saved_offsets reply size pieces
typeset -a flags accents=(bold bold bold) marks=('#' '+' '*')
if (( $# )); then
  [[ $# == 1 && $1 == --mouse ]] || { print -ru2 -- 'Usage: rhythm-score.zsh [--mouse]'; exit 2; }
  (( ${zdraw_features[(Ie)mouse]} )) && flags=(mouse)
fi
typeset -A colors ev
typeset -i voice=2 playing=0 beat=1 rows cols row stride i t hits together step value
typeset key focus=period cell attr state REPLY
saved_periods=("${periods[@]}") saved_offsets=("${offsets[@]}")
draw-score() {
  zdraw position stdscr size || return 1
  rows=$size[5] cols=$size[6]
  zdraw clear stdscr || return 1
  if (( rows<15 || cols<34 )); then
    zdraw spansclip stdscr 0 0 "$cols" bold 'Resize to 34 x 15; q quits.' || return 1
  else
    stride=$((cols>=58 ? 3 : 1))
    state=stopped
    (( playing )) && state=playing
    zdraw spans stdscr 0 1 bold 'SCORE' '' "   $state   $beat / 16" || return 1
    zdraw-inline-values stdscr 2 1 3 "$((cols-2))" "$focus" -- '' "$voices[$voice] hits every" \
      period "$periods[$voice]" '' 'beats, offset by' offset "$offsets[$voice]" '' 'beats.' || return 1
    pieces=()
    for (( t=1; t<=16; t++ )); do
      if (( stride==3 )); then pieces+=('' "${(l:2::0:)t} ")
      elif (( (t-1)%4==0 )); then pieces+=(bold "$(((t-1)/4+1))")
      else pieces+=('' ' '); fi
    done
    zdraw spans stdscr 5 7 "${pieces[@]}" || return 1
    for (( i=1; i<=3; i++ )); do
      row=$((5+i))
      attr=''
      (( i==voice )) && attr=bold,underline
      zdraw spans stdscr "$row" 1 "$attr" "$voices[$i]" || return 1
      pieces=()
      for (( t=1; t<=16; t++ )); do
        cell='.' attr=''
        if (( (t-1)%periods[i] == offsets[i] )); then cell=$marks[$i]; attr=$accents[$i]; fi
        (( playing && t==beat )) && attr=reverse
        pieces+=("$attr" "$cell")
        (( stride==3 )) && pieces+=('' '  ')
      done
      zdraw spans stdscr "$row" 7 "${pieces[@]}" || return 1
    done
    together=0
    for (( t=1; t<=16; t++ )); do
      hits=0
      for (( i=1; i<=3; i++ )); do
        (( (t-1)%periods[i] == offsets[i] )) && (( ++hits ))
      done
      (( hits==3 )) && (( ++together ))
    done
    zdraw spans stdscr 10 1 '' 'Three voices together: ' bold "$together / 16" || return 1
    state='Enter keep   Esc revert'
    if [[ "${(j:,:)periods}" != "${(j:,:)saved_periods}" || "${(j:,:)offsets}" != "${(j:,:)saved_offsets}" ]]; then
      state='Preview   Enter keep   Esc revert'
    fi
    zdraw spansclip stdscr "$((rows-3))" 1 "$((cols-1))" '' "$state" || return 1
    zdraw spansclip stdscr "$((rows-2))" 1 "$((cols-1))" '' 'Tab value   h/l -/+   j/k voice' || return 1
    zdraw spansclip stdscr "$((rows-1))" 1 "$((cols-1))" '' 'Space play/pause   q quit' || return 1
  fi
  zdraw move stdscr "$((rows-1))" "$((cols-1))" || return 1
  zdraw refresh stdscr
}
zdraw init || exit 1
{
  zdraw colorinfo colors || exit 1
  if [[ -z ${NO_COLOR:-} ]] && (( colors[colors]==256 && colors[default_colors] )); then
    accents=(bold,215/default bold,81/default bold,176/default)
  fi
  while true; do
    draw-score || exit 1
    zdraw timeout stdscr "$((playing ? 180 : -1))" || exit 1
    if ! zdraw event stdscr ev "${flags[@]}"; then
      (( playing )) || exit 1
      beat=$((beat%16+1))
      continue
    fi
    case $ev[type] in
      resize) zdraw resize "$ev[rows]" "$ev[columns]" nosave || exit 1; continue ;;
      mouse)
        if (( cols>=34 && rows>=15 )) && [[ " $ev[buttons] " == *' CLICKED1 '* || " $ev[buttons] " == *' PRESSED1 '* ]]; then
          if (( ev[y]>=6 && ev[y]<=8 && ev[x]>=7 && ev[x]<7+16*stride )); then
            voice=$((ev[y]-5))
            offsets[voice]=$(((ev[x]-7)/stride%periods[voice]))
            focus=offset
          else
            if zdraw-inline-values-hit "$ev[y]" "$ev[x]" "${reply[@]}"; then focus=$REPLY; fi
          fi
        fi
        continue ;;
      key) key=$ev[key] ;; character) key=$ev[text] ;; *) continue ;;
    esac
    [[ $key == q ]] && break
    (( cols>=34 && rows>=15 )) || continue
    case $key in
      ' ') (( playing=!playing )) ;;
      $'\t') if [[ $focus == period ]]; then focus=offset; else focus=period; fi ;;
      k|UP) voice=$(((voice+1)%3+1)) ;; j|DOWN) voice=$((voice%3+1)) ;;
      h|LEFT|l|RIGHT)
        step=1
        [[ $key == (h|LEFT) ]] && step=-1
        if [[ $focus == period ]]; then
          value=$((periods[voice]+step))
          (( value>=2 && value<=8 )) || continue
          periods[voice]=$value
          (( offsets[voice]>=value )) && offsets[voice]=$((value-1))
        else
          offsets[voice]=$(((offsets[voice]+step+periods[voice])%periods[voice]))
        fi
        ;;
      $'\r'|$'\n'|ENTER) saved_periods=("${periods[@]}"); saved_offsets=("${offsets[@]}") ;;
      $'\e') periods=("${saved_periods[@]}"); offsets=("${saved_offsets[@]}") ;;
    esac
  done
} always {
  zdraw end
}

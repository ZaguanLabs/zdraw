#!/usr/bin/env zsh
# Explore one 16-step rhythm as concentric rings or a pad sequencer.
emulate -R zsh
setopt extendedglob
module_path=("${0:A:h:h}/.build/modules")
zmodload zdraw && zmodload zsh/mathfunc || exit 1
typeset -a voices=(Kick Snare Hat) masks=(4369 4112 21845)
typeset -a bit=(1 2 4 64 8 16 32 128) palette faint bright size lut
typeset -A screen ink info event cached_screen cached_ink
typeset -i beat=1 voice=1 playing=0 rows cols radius cx cy rich=0 dots=1
typeset body title quiet band white key orbit_signature view=orbit
typeset -i idx

# Sparse 2 x 4 dot cells. Later strokes own the color of intersecting cells.
point() {
  local -i px=$1 py=$2
  (( px>=0 && py>=0 )) || return 0
  local address="$((py/4)),$((px/2))"
  (( screen[$address] |= bit[(px%2)*4+(py%4)+1] ))
  # Keep a bright hit legible where the moving hand crosses it.
  if (( $3!=7 || ink[$address]<4 )); then
    ink[$address]=$3
  fi
}
stroke() {
  local -i sx=$1 sy=$2 dx=$(($3-$1)) dy=$(($4-$2)) n k
  local style=$5
  n=$((abs(dx)>abs(dy) ? abs(dx) : abs(dy)))
  (( n )) || { point "$sx" "$sy" "$style"; return; }
  for ((k=0;k<=n;k++)); do point "$((sx+k*dx/n))" "$((sy+k*dy/n))" "$style"; done
}
position-on-ring() {
  # Caller owns x and y. First step is at twelve o'clock.
  local -F angle=$((($1-1)*0.392699081698724))
  (( x=int(cx+0.5+$2*sin(angle)), y=int(cy+0.5-$2*cos(angle)) ))
}
orbit() {
  local -i r x y t v angle firstx firsty lastx lasty i j dot total
  local -a trace
  local signature="$radius $cx $cy $voice ${(j:,:)masks}"
  if [[ $signature != "$orbit_signature" ]]; then
    screen=() ink=()
    for ((v=1;v<=3;v++)); do
      r=$((radius*(13-v*2)/11))
      for ((angle=0;angle<360;angle+=2)); do
        x=$((int(cx+0.5+r*sin(angle*0.017453293))))
        y=$((int(cy+0.5-r*cos(angle*0.017453293))))
        point "$x" "$y" "$v"
      done
      # Connecting successive hits makes the spacing of each rhythm visible.
      total=0
      for ((t=1;t<=16;t++)); do
        (( masks[v] & (1<<(t-1)) )) || continue
        position-on-ring "$t" "$r"
        if (( total )); then stroke "$lastx" "$lasty" "$x" "$y" "$v"
        else firstx=$x firsty=$y; fi
        lastx=$x lasty=$y; (( ++total ))
      done
      (( total > 1 )) && stroke "$lastx" "$lasty" "$firstx" "$firsty" "$v"
    done
    for ((v=1;v<=3;v++)); do
      r=$((radius*(13-v*2)/11))
      for ((t=1;t<=16;t++)); do
        (( masks[v] & (1<<(t-1)) )) || continue
        position-on-ring "$t" "$r"
        dot=$((v==voice && radius>=16 ? 2 : 1))
        for ((i=-dot;i<=dot;i++)); do
          for ((j=-dot;j<=dot;j++)); do
            (( i*i+j*j<=dot*dot+1 )) && point "$((x+i))" "$((y+j))" "$((3+v))"
          done
        done
      done
    done
    cached_screen=("${(@kv)screen}") cached_ink=("${(@kv)ink}")
    orbit_signature=$signature
  else
    screen=("${(@kv)cached_screen}") ink=("${(@kv)cached_ink}")
  fi
  position-on-ring "$beat" "$((radius+2))"
  stroke "$cx" "$cy" "$x" "$y" 7
  local addr style mark
  for ((y=(cy-radius-3)/4;y<=(cy+radius+3)/4;y++)); do
    trace=()
    for ((x=(cx-radius-3)/2;x<=(cx+radius+3)/2;x++)); do
      addr="$y,$x"
      if (( ${+screen[$addr]} )); then
        style=$palette[ink[$addr]] mark=$lut[screen[$addr]+1]
        if (( !dots )); then
          mark='.'
          (( ink[$addr]==7 )) && mark='/'
          (( ink[$addr]>=4 && ink[$addr]<=6 )) && mark='o'
        fi
      else style=$body mark=' '; fi
      trace+=("$style" "$mark")
    done
    zdraw spans stdscr "$y" "$(((cx-radius-3)/2))" "${trace[@]}" || return 1
  done
}
pads() {
  local -i w=$(( (cols-5)/16 )) v t y row x start=4 h
  (( w>5 )) && w=5
  (( w<1 )) && w=1
  h=$(((rows-9)/3))
  (( h<2 )) && h=2
  (( h>5 )) && h=5
  local -a on=(234/122 234/216 234/183) off=(80/238 180/238 147/238)
  local style face word prefix
  local -a rim=(158/122 223/216 225/183)
  local -a spans
  for ((v=1;v<=3;v++)); do
    y=$((start+(v-1)*(h+1)))
    prefix='  '; (( v==voice )) && prefix='> '
    zdraw spans stdscr "$((y-1))" 2 "$bright[v]" "$prefix$voices[v]" || return 1
    for ((row=0;row<h;row++)); do
      spans=()
      for ((t=1;t<=16;t++)); do
        if (( masks[v] & (1<<(t-1)) )); then
          style=$on[v]; face=' '
          (( rich )) || { style=reverse; face=' '; }
          (( w==1 )) && face='#'
        else
          style=$off[v]; face=' '
          (( rich )) || style=$body
          if (( row==h/2 )); then face='·'; (( dots )) || face='.'; fi
        fi
        if (( rich && dots && row==0 && w>=3 )); then
          if (( masks[v] & (1<<(t-1)) )); then style=$rim[v]; else style=241/238; fi
          face='▀'
          word=${(l:w-1::▀:)face}
        else
          if (( row==h/2 && w>=4 )); then
            face=${(l:2::0:)t}
            (( t==beat )) && face=">$face"
          elif (( t==beat && row==h/2 )); then face='>'; fi
          word=${(l:w-1:: :)face}
          (( w==1 )) && word=$face
        fi
        spans+=("$style" "$word")
        (( w>1 )) && spans+=("$body" ' ')
        (( t%4==0 && t<16 )) && spans+=("$body" ' ')
      done
      zdraw spans stdscr "$((y+row))" 2 "${spans[@]}" || return 1
    done
  done
  local note=rest
  (( masks[voice] & (1<<(beat-1)) )) && note=hit
  zdraw spans stdscr 1 2 "$bright[voice]" "$voices[voice]" "$body" "  /  step ${(l:2::0:)beat}  /  $note"
}
render() {
  zdraw position stdscr size || return 1
  rows=$size[5] cols=$size[6]
  zdraw fill stdscr 0 0 "$rows" "$cols" "$body" ' ' || return 1
  if (( rows<15 || cols<34 )); then
    zdraw spansclip stdscr 0 0 "$cols" "$title" 'Orbit needs 34 x 15 / q quit' || return 1
  else
    local -i wide=$((cols>=72 && rows>=19)) top=2 bottom x y t v row
    local -a strip
    local label state='PAUSED' prefix pad
    (( playing )) && state='PLAYING'
    local mast=' ORBIT '; [[ $view == pads ]] && mast=' PADS '
    zdraw spans stdscr 0 1 "$band" "$mast" "$title" '  Rhythm sequencer' || return 1
    zdraw spans stdscr 0 "$((cols-9))" "$quiet" "$state" || return 1
    if [[ $view == pads ]]; then
      pads || return 1
    else
      if (( wide )); then
        bottom=$((rows-3))
        radius=$((2*(bottom-top)-3))
        (( radius>cols-44 )) && radius=$((cols-44))
        (( radius>46 )) && radius=46
        cx=$((cols-38)) cy=$(((top+bottom)*2))
      else
        bottom=$((rows-6))
        radius=$((2*(bottom-top)-2))
        (( radius>cols-6 )) && radius=$((cols-6))
        (( radius>32 )) && radius=32
        cx=$cols cy=$(((top+bottom)*2))
      fi
      orbit || return 1
      if (( wide )); then
        x=$((cols-36)) y=$((rows/2-6))
        zdraw spans stdscr "$y" "$x" "$quiet" 'PATTERN   /   16 STEPS' || return 1
        for ((v=1;v<=3;v++)); do
          row=$((y+2+(v-1)*3))
          prefix='  '; (( v==voice )) && prefix='> '
          zdraw spans stdscr "$row" "$x" "$bright[v]" "$prefix$voices[v]" || return 1
          strip=()
          for ((t=1;t<=16;t++)); do
            if (( masks[v] & (1<<(t-1)) )); then
              label='#'; (( dots )) && label='■'
              strip+=("$bright[v]" "$label")
            else label='.'; (( dots )) && label='·'; strip+=("$quiet" "$label"); fi
            (( t%4==0 )) && strip+=("$body" '  ')
          done
          zdraw spans stdscr "$((row+1))" "$((x+2))" "${strip[@]}" || return 1
        done
        pad=''
        for ((t=1;t<beat;t++)); do pad+=' '; (( t%4==0 )) && pad+='  '; done
        zdraw spans stdscr "$((y+10))" "$((x+2))" "$white" "${pad}^" || return 1
        y=$((y+12))
      else
        x=2 y=$((rows-5))
      fi
      label=rest
      (( masks[voice] & (1<<(beat-1)) )) && label=hit
      zdraw spans stdscr "$y" "$x" "$bright[voice]" "$voices[voice]" "$body" "  /  step ${(l:2::0:)beat}  /  $label" || return 1
      if (( !wide )); then
        strip=()
        for ((t=1;t<=16;t++)); do
          if (( masks[voice] & (1<<(t-1)) )); then label='#'; else label='.'; fi
          if (( t==beat )); then strip+=("$band" "$label"); else strip+=("$bright[voice]" "$label"); fi
          (( t%4==0 )) && strip+=("$body" ' ')
        done
        zdraw spans stdscr "$((y+1))" "$x" "${strip[@]}" || return 1
      fi
    fi
    zdraw spans stdscr "$((rows-2))" 1 "$quiet" 'h/l step   Tab voice   x hit/rest' || return 1
    zdraw spansclip stdscr "$((rows-1))" 1 "$((cols-1))" "$quiet" 'Space play/pause  v view  q quit' || return 1
  fi
  zdraw move stdscr "$((rows-1))" "$((cols-1))" && zdraw refresh stdscr
}
zdraw init || exit 1
{
  zdraw colorinfo info || exit 1
  if (( info[colors]==256 )) && [[ -z ${NO_COLOR:-} ]]; then
    rich=1
    body=252/234 title=bold,255/234 quiet=250/234 band=bold,234/122 white=bold,255/234
    faint=(35/234 167/234 68/234) bright=(bold,122/234 bold,216/234 bold,183/234)
  else
    body='' title=bold quiet='' band=reverse white=bold
    faint=('' '' '') bright=(bold bold bold)
  fi
  [[ ${LC_ALL:-${LC_CTYPE:-$LANG}} == (#i)*utf* ]] || dots=0
  [[ ${1-} == --ascii ]] && dots=0
  palette=("${faint[@]}" "${bright[@]}" "$white")
  typeset -A measure
  for key in ⣿ ▀ ■ ·; do
    (( dots )) || break
    zdraw textinfo measure "$key" && (( measure[width]==1 )) || dots=0
  done
  if (( dots )); then
    for ((idx=0;idx<256;idx++)); do
      printf -v key '%04x' $((10240+idx))
      printf -v key '%b' "\\u$key"
      lut+=("$key")
    done
  fi
  while true; do
    render || exit 1
    zdraw timeout stdscr "$((playing ? 135 : 250))" || exit 1
    while ! zdraw event stdscr event; do
      [[ -t 0 ]] || exit 1
      if (( playing )); then beat=$((beat%16+1)); continue 2; fi
    done
    case $event[type] in
      resize) zdraw resize "$event[rows]" "$event[columns]" nosave || exit 1; continue ;;
      key) key=$event[key] ;; character) key=$event[text] ;; *) continue ;;
    esac
    case $key in
      q) break ;;
      v) if [[ $view == orbit ]]; then view=pads; else view=orbit; fi ;;
      h|LEFT) beat=$(((beat+14)%16+1)) ;;
      l|RIGHT) beat=$((beat%16+1)) ;;
      $'\t') voice=$((voice%3+1)) ;;
      x) (( masks[voice] ^= 1<<(beat-1) )) ;;
      ' ') (( playing=!playing )) ;;
    esac
  done
} always { zdraw end }

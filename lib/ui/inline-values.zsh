# SPDX-License-Identifier: LicenseRef-Zsh
# Zsh licence: ../../LICENCE

# window row col height width focused-id [style utilities] -- [id text ...]
# Each pair is an indivisible run. An empty ID denotes ordinary prose.
function zdraw-inline-values {
  emulate -L zsh
  (( $# >= 7 )) && [[ ${(t)reply} == (array|array-local) ]] ||
    { _zdraw_ui_error 1 "${(%):-%N}" 'expected a writable reply array and a rectangle, focus and runs'; return $?; }
  local _zui_win=$1 _zui_focus=$6 _zui_id _zui_text _zui_role
  local -i _zui_y _zui_x _zui_h _zui_w _zui_row=0 _zui_used=0 _zui_i
  local -a _zui_util=(key:underline focus:bold focus:reverse) _zui_spans _zui_hits
  local -A _zui_seen _zui_info _zui_styles zdraw_ui_style
  _zdraw_ui_rect "${@[1,5]}" || return
  shift 6
  while (( $# )) && [[ $1 != -- ]]; do _zui_util+=("$1"); shift; done
  (( $# )) || { _zdraw_ui_error 1 "${(%):-%N}" 'missing -- before inline runs'; return $?; }
  shift
  (( $# % 2 == 0 && $# <= 128 )) ||
    { _zdraw_ui_error 1 "${(%):-%N}" 'expected at most 64 ID/text pairs'; return $?; }

  for _zui_role in normal key key,focus; do
    zdraw-ui-style "$_zui_role" "${_zui_util[@]}" || return
    [[ $zdraw_ui_style[border] == none && $zdraw_ui_style[align] == left &&
       $zdraw_ui_style[px] == 0 && $zdraw_ui_style[py] == 0 ]] ||
      { _zdraw_ui_error 1 "${(%):-%N}" 'inline runs use left alignment and zero border/padding'; return $?; }
    _zui_styles[$_zui_role]=$zdraw_ui_style[style]
  done

  # Resolve every placement before repainting or publishing the hit map.
  while (( $# )); do
    _zui_id=$1 _zui_text=$2 _zui_role=normal
    shift 2
    if [[ -n $_zui_id ]]; then
      [[ ${#_zui_id} -le 48 && $_zui_id == [A-Za-z_]* && $_zui_id != *[^A-Za-z0-9_-]* &&
         -z ${_zui_seen[$_zui_id]-} ]] ||
        { _zdraw_ui_error 1 "${(%):-%N}" 'invalid or repeated inline ID'; return $?; }
      _zui_seen[$_zui_id]=1
      _zui_role=key
      [[ $_zui_id == "$_zui_focus" ]] && _zui_role=key,focus
    fi
    (( ${#_zui_text} <= 4096 )) || { _zdraw_ui_error 1 "${(%):-%N}" 'run exceeds 4096 characters'; return $?; }
    zdraw textinfo _zui_info "$_zui_text" || return
    (( _zui_info[width] > 0 && _zui_info[width] <= _zui_w )) ||
      { _zdraw_ui_error 1 "${(%):-%N}" 'each run needs positive width and must fit one row'; return $?; }
    if (( _zui_used + _zui_info[width] > _zui_w )); then
      (( ++_zui_row )); _zui_used=0
    fi
    (( _zui_row < _zui_h )) || { _zdraw_ui_error 1 "${(%):-%N}" 'runs exceed rectangle height'; return $?; }
    _zui_spans+=("$((_zui_y+_zui_row))" "$((_zui_x+_zui_used))" "$_zui_styles[$_zui_role]" "$_zui_text")
    if [[ -n $_zui_id ]]; then
      _zui_hits+=("$_zui_id" "$((_zui_y+_zui_row))" "$((_zui_x+_zui_used))" "$_zui_info[width]")
    fi
    (( _zui_used += _zui_info[width]+1 ))
  done
  [[ -z $_zui_focus || -n ${_zui_seen[$_zui_focus]-} ]] ||
    { _zdraw_ui_error 1 "${(%):-%N}" 'focus must name a value in this paragraph'; return $?; }
  zdraw fill "$_zui_win" "$_zui_y" "$_zui_x" "$_zui_h" "$_zui_w" "$_zui_styles[normal]" ' ' || return
  for (( _zui_i=1; _zui_i<=${#_zui_spans}; _zui_i+=4 )); do
    zdraw spans "$_zui_win" "${(@)_zui_spans[_zui_i,_zui_i+3]}" || return
  done
  reply=("${_zui_hits[@]}")
}

# Window-local row and column, followed by the map from the latest draw.
function zdraw-inline-values-hit {
  emulate -L zsh
  REPLY=''
  (( $# >= 2 && ($# - 2) % 4 == 0 && $# <= 258 )) || return 1
  _zdraw_ui_uint "$1" && _zdraw_ui_uint "$2" || return 1
  local -i _zui_y=$((10#$1)) _zui_x=$((10#$2))
  shift 2
  while (( $# )); do
    _zdraw_ui_uint "$2" && _zdraw_ui_uint "$3" && _zdraw_ui_uint "$4" || return 1
    if (( _zui_y == 10#$2 && _zui_x >= 10#$3 && _zui_x < 10#$3+10#$4 )); then
      REPLY=$1
      return 0
    fi
    shift 4
  done
  return 1
}

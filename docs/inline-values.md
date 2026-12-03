# Editable values inside a sentence

Make a value in ordinary prose focusable, draw a second view of the same
value, and let either view change it. This experimental Zsh companion handles
cell measurement, line breaks, styled rendering and hit-testing. The application
supplies stable IDs, owns its values and decides what an edit or a commit means.

## Try the retention calendar

```sh
.build/zsh/Src/zsh -df examples/retention-calendar.zsh --mouse
```

The [calendar](../examples/retention-calendar.zsh) starts with one synthetic
backup per day in June 2026 and a seven-day policy. June 30 is included, so the
first retained day is June 24. Click June 16. The sentence becomes **15 days**,
and the preview shows eight additional backups kept. Enter saves this policy
for the session. Escape reverts to the last saved value. All edits, including
Save, operate on this in-memory example.

![Calendar showing the proposed June 16 cutoff and the saved June 24 cutoff](inline-values/calendar.png)

For the same edit using the keyboard, press **Tab**, **k**, then **h**. Tab
moves focus to the calendar, k moves the cutoff one week earlier, and h moves
it one more day. Left/Right or h/l move a day. Up/Down or k/j move a week.
With focus on the sentence, Left/Right or h/l decrease or increase the number
of days. Moving the cutoff one day earlier keeps one more day. Press q to quit. Omit `--mouse` for keyboard-only use.

At 38×16 the value wraps to the next line, the summary moves below the month,
and the selected cutoff stays visible. The calendar uses marks as well as color.
The cutoff marker (`>`) includes that day. A star (`*`) marks a newly kept
backup and a minus (`-`) marks one that would expire. The example uses a resize hint below 34×16.

![Monochrome narrow calendar showing the same draft policy](inline-values/narrow.png)

## Draw a paragraph

Source the passive loader after setting up the matching module. Inside an
initialized session, declare an ordinary writable `reply` array. The rectangle
is given in **window-local** row, column, height and width. This snippet fits
the paragraph into two rows and remembers where the editable value landed.

```zsh
source ./lib/zdraw-inline-values.zsh
typeset -a reply value_cells
typeset REPLY focus=days
typeset -i days=7

zdraw-inline-values stdscr 2 1 2 36 "$focus" -- \
  '' 'Keep daily backups' '' 'from the last' days "$days days" || return 1
value_cells=("${reply[@]}")
```

After `--`, pass alternating IDs and visible text. An empty ID denotes prose.
Each run occupies one line and adjacent runs have one separating space. Split
prose into phrases where a line break is acceptable. A control can contain
spaces, combining characters or wide text within the native drawing contract.
It stays together when the paragraph wraps.

Nonempty IDs follow the document ID grammar (an ASCII letter or underscore,
then letters, digits, underscores or hyphens, at most 48 characters). They must
be unique within the paragraph. Pass an empty focus when another view has focus.
A nonempty focus must name a control. Each call accepts up to 64 runs with up
to 4,096 characters per run. Each run must occupy at least one cell and fit a
row. The complete layout must fit the supplied rectangle.

The basic treatment underlines values and reverses the focused value. Supply
existing style utilities before `--` to change it, for example
`fg=text bg=canvas key:fg=accent focus:bold` with an initialized theme.
The resolved states are `normal` for prose and the background, `key` for
a value, and `key,focus` for the focused value. Alignment is left with zero
padding and no border. Surround the paragraph with your own layout.

The draw validates IDs, geometry, fit and utilities before clearing the
rectangle. It paints the full rectangle, clearing old text after a shrink or
reflow. On success, `reply` holds groups of **ID, row, first column, width** in
reading order. The right edge is exclusive. Empty content clears the rectangle
and returns an empty map. A failed draw preserves the previous output array.
If a native draw leaves partially drawn cells, discard that frame's hit
targets and repaint before accepting input.

## Handle an action

```zsh
# For stdscr, mouse-event coordinates already match the window coordinates.
if zdraw-inline-values-hit "$event[y]" "$event[x]" "${value_cells[@]}"; then
  focus=$REPLY
fi
```

A hit returns success and the ID in the writable scalar `REPLY`. A miss returns
1 and clears it. For another window, subtract its screen origin before querying.
Keep each map with its window and replace it after layout changes. Derive
keyboard focus order from the IDs or supply an application-specific order.
The companion leaves input reads, terminal modes and frame presentation to the
caller. The examples request mouse events only with the explicit flag and use
`zdraw end` during cleanup.

## A second use in a visual rhythm score

```sh
.build/zsh/Src/zsh -df examples/rhythm-score.zsh --mouse
```

The [score](../examples/rhythm-score.zsh) uses the same draw and hit functions
for two values, a period and an offset. Press Space to start its visual
playhead. Tab to the offset and press h twice to move the clap onto the kick.
All three voices now coincide on beats 1 and 13. Click a beat to shift a track
or click its sentence value to focus it. The application owns the 16-step
model and its in-memory commit/revert behavior.

[Watch the score change and the playhead advance in xterm.](inline-values/score.gif)

## Evidence and scope

The real xterm captures above use xterm 407 with DejaVu Sans Mono 11 on Linux,
the matching Zsh 5.9.2 build and `C.UTF-8`. The 80×24 run uses
`xterm-256color` and the 38×16 run uses `vt100`. The [PTY checks](../tests/test_inline_values.py)
cover resize, date and text selection, wide and combining text, invalid layouts,
repainting, keyboard fallback, terminal restoration and both applications.

For a separate correctness comparison, a disposable restic 0.18.1 repository
held 30 snapshots of one file from one host, taken at noon UTC each day of June
2026. For each N from 1 to 30 we compared the actual marked calendar dates with
the keep set from `restic forget --keep-daily N --dry-run --json`.
This dataset exercises inclusive cutoffs with exactly one snapshot per day.
Restic is a development comparison only. Human usability and comparative
editing speed remain open questions for this experimental component.

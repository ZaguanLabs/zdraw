# Text queries, document reflow and terminal review

The baseline is `cb379f9d7915f6b20841b9768fd12e3c727b56ef` (v0.1.5). Runs
used the matching public Zsh 5.9.2 build, GCC 15.2 `-O2`, wide ncurses
6.5.20250802, Linux x86-64 on a Ryzen 9 5950X, and a drained 24×80 PTY with
`TERM=xterm-256color` and `LC_ALL=C.UTF-8`. Timing trials alternated builds on
one logical CPU. Callgrind and Zsh function profiles ran separately.

## Native word movement

Before the change, `zdraw_word_read` accounted for 68% of collected instructions
for a caret near the start of an 8 KiB ASCII source buffer. The query decoded
each scalar and looked up its Unicode properties even after finding both
neighboring stops. It now uses a small ASCII table generated from the same
Unicode data and skips property lookup and segmentation after the next stop.
It still validates the entire input, counts original bytes through Zsh Meta
escapes, and enforces the one-MiB limit before scanning the boundaries.

| Fixture and caret | Baseline µs/call | Updated µs/call | Speedup |
| --- | ---: | ---: | ---: |
| Short source line | 8.31 | 7.72 | 1.08× |
| 8 KiB ASCII source, near start | 172.40 | 43.93 | 3.92× |
| 8 KiB ASCII source, near end | 191.44 | 75.64 | 2.53× |
| 8.6 KiB mixed UTF-8 source, near start | 208.50 | 99.75 | 2.09× |
| 8.6 KiB mixed UTF-8 source, near end | 218.12 | 137.35 | 1.59× |

These are medians of seven fresh shell trials with 25 warmup calls and 1,000
measured calls each. The long fixtures use repeated source fragments with
punctuation and numbers. The mixed fixture also uses a combining mark, a CJK
character and a joined emoji. The near-start and near-end queries use byte 7
and byte length minus 15 respectively. Final results and PTY byte streams match
for every trial. This measures the builtin and shell dispatch, independent of
editor rendering. [Raw native results](results/native-2026-12-02.json).

Callgrind collected 377.3M → 27.0M instructions for the near-start ASCII case
and 496.4M → 214.5M for the corresponding mixed case (180 calls, plus warmup
and other harness builtin calls). These counts describe the work instrumented
by Valgrind 3.24. UTF-8 decoding remains a substantial cost. The
shared byte-limit pass now accounts for 62% of collected instructions in the
near-start ASCII case. A one-pass scanner would need to retain bounded
lookahead and validate the suffix before publishing a result.

The staged ELF module was 197,144 bytes in both builds. Tests cover every byte
offset in the 1,944 pinned Unicode word conformance cases. Additional checks
cover malformed suffixes, metafied NUL, and the original-byte size limit after
both stops are known.

## Native text measurement

Two timing runs on the intermediate build found the long ASCII `textinfo`
control about 2.8 µs slower per call, even though Callgrind counted identical
instructions in the query and its decoder. The default cell policy now
measures the leading printable ASCII run directly. It leaves the final ASCII
character available to absorb a following combining mark, then validates and
measures the remainder as before. The explicit grapheme policies use their
existing segmentation paths.

| Fixture | Baseline µs/call | Updated µs/call |
| --- | ---: | ---: |
| 8 KiB ASCII | 44.69 | 28.80 |
| 64 bytes of ASCII | 7.65 | 7.32 |
| Short mixed Unicode | 8.33 | 8.44 |

The 8 KiB case dropped from 94.4M to 13.8M collected Callgrind instructions.
Both builds also matched retained results and PTY byte streams on the
`wrap-long` and `spans-unicode` controls, which differed in elapsed time by
under 1%. [Raw native results](results/native-2026-12-02.json).

## Document reflow and drawing

In the large changing-width document workload, `zprof` measured 3,384 calls
to the byte-count helper across 47 frames. Its self time was 10.3% of the
profile. The helper now uses Zsh's local `MULTIBYTE` option to count bytes,
avoiding a locale change for each source block and wrapped line.

| Document workload | Baseline ms/frame | Updated ms/frame | Reduction |
| --- | ---: | ---: | ---: |
| Small, fixed width | 4.864 | 4.604 | 5.3% |
| Small, alternating width | 5.136 | 4.711 | 8.3% |
| Large, fixed width | 7.191 | 6.506 | 9.5% |
| Large, alternating width | 6.974 | 6.531 | 6.4% |

Seven trials per case measured 45 frames per process after two warmup frames.
The comparison includes the byte-count and native `textinfo` changes. It
times reflow and drawing separately from staging and presentation. Snapshots,
terminal byte streams and resource records match the baseline in all four
cases. Both widths in the large fixture produce the same visible lines.
[Raw component results](results/document-2026-12-02.json).

For application code, reusing compiled lines matters more. A variant of the
same fixture held the width fixed and alternated `zdraw-document-scroll down`
and `up` before drawing. Calling `zdraw-document-reflow` before each scroll
raised the work median from **3.34 to 6.56 ms** for the large document and from
**2.94 to 4.69 ms** for the small one. Both variants used the updated build
and matched snapshots, terminal output and resources. The
[reader example](../examples/document.zsh) already uses the faster pattern.
It scrolls or clamps the retained document, reflows for a new wrap width, and
draws using the resulting viewport.

## Developing and reviewing a composition

The [review demo](../docs/recipes/review-composition.md) uses three existing
components with one theme. The updated title surface gives the screen a clear
top edge. The `>` beside a pane title follows keyboard focus, including in
[monochrome](../docs/review-composition/mono.png). The footer uses `zdraw-help`
and adapts to the [narrow detail pane](../docs/review-composition/narrow-detail.png).
The focus label and the shortcut descriptions come from application state.
Related captures cover [wide dark](../docs/review-composition/dark.png),
[light](../docs/review-composition/light.png),
[short](../docs/review-composition/short.png), and
[empty](../docs/review-composition/empty.png) states. PTY tests exercise focus
changes, live resize, panning, fallback and terminal restoration. The xterm
captures use DejaVu Sans Mono 11 and are recorded separately from profiling.

## Input and output pressure

The existing latency harness sent 200 keys per scenario and checked order
and terminal restoration on the intermediate build. Its renderer uses spans.
A local PTY observed these completion times. The 50 ms drain pauses were
injected conditions. Emulator paint remains outside this measurement.

| Input and output mode | Median ms | p95 ms |
| --- | ---: | ---: |
| Individual keys | 0.21 | 0.28 |
| Bursts of eight keys | 1.15 | 2.00 |
| Bursts and a 50 ms output pause | 1.44 | 51.78 |
| Bursts, pause and resize | 50.45 | 52.55 |

## Compatibility and lifecycle checks

All 194 tests passed with each matching public Zsh build, 5.8 and 5.9.2, on
Linux with wide ncurses.

The seeded differential compared 5,400 `textinfo` and `textpos` calls across
cell and grapheme policies. Statuses and complete output associations matched
v0.1.5. Another 600 inherited drawing operations matched stock `zcurses` in
statuses, retained cells and terminal bytes. The Unicode edit and text
measurement fixtures passed Memcheck with zero memory errors and zero
definitely or indirectly lost bytes. Two 1,000-cycle stress runs, standalone
and with stock curses, both restored terminal modes.

## Experiments with the clearest payoff

| Direction | Evidence and the next comparison |
| --- | --- |
| Speed up frequently edited documents | Fixed-width scrolling through compiled lines took about half the time of reflowing on each scroll. Measure source edits followed by compilation separately, retaining the current public state validation. Include edits that change text at the same width and resize that preserves a reading position. |
| Reduce repeated style work in forms | Style resolution was 38% of self time in the large edit-and-redraw `zprof` fixture. Compare resolving the small group of styles once per draw against the existing per-field resolution. Preserve mutable themes and local field overrides, and compare invalid, focused and narrow forms cell for cell. |
| Make a dense monitoring screen readable and fast | About 95% of the repeated large canvas draw profile split between reading the retained raster and encoding rows. Compare a small chart or meter composition with the current character canvas on the same samples. Measure unchanged rows separately from new samples and inspect how much context survives at 40 columns and in monochrome. A measured need for smoother updates would justify comparing row reuse through the existing prepared-row API. |
| Measure actual input-to-paint behavior | This sweep separates drawing, staging and terminal writes. Apply a deterministic key sequence to the same review or form screen in two emulators and record both presentation completion and the first visible frame. Include a slow output drain and resize to identify where optimizing CPU work can improve the experience. |

The [task monitor](../docs/recipes/task-monitor.md) gives the visual study a
concrete baseline. Leave the selected task and its last known progress visible
while inspecting the queue. At a width that fits both, put a short history
beside the queue with its numeric range and latest value. At a narrow width,
keep the active task and numeric summary above the queue and put history on
its existing tab. Grow and shrink with a paused task selected to check that
selection, progress and keyboard focus survive the transition. Compare the
result against the existing tabs with the same samples and controls.

For `textwrap`, the 8 KiB ASCII profile attributed about 2% of recorded
instructions to character decoding and 14% to libc's `_int_malloc` alone.
Key formatting and hashing were also prominent. The next comparison there
would target the cost of constructing the current result association and
preserve every field and byte offset.

## Repeat the measurements

Build the working tree and the baseline in separate checkouts using the same
[public source setup](../docs/building.md). The module paths must match the ABI
of the shell selected by each driver. Run timing commands on an otherwise idle
system. The commands below assume the baseline is in `.build/word-baseline`.

```sh
git worktree add --detach .build/word-baseline cb379f9
(cd .build/word-baseline && make build)
make build
python3 benchmarks/native.py --trials 7 --iterations 1000 \
  --workloads textinfo textinfo-long textinfo-unicode wrap-long word-short word-long-start \
    word-long-end word-unicode-start word-unicode-end spans-unicode \
  --baseline-modules .build/word-baseline/.build/modules > .build/word-times.json
python3 benchmarks/components.py --trials 7 --frames 45 --workloads document \
  --baseline-root .build/word-baseline > .build/document-times.json
python3 benchmarks/native.py --trials 1 --iterations 180 \
  --workloads word-long-start word-long-end word-unicode-start word-unicode-end \
  --callgrind .build/word-callgrind
callgrind_annotate --auto=no .build/word-callgrind/word-long-start.0
python3 scripts/capture-design-study.py --example review-composition \
  --output .build/review-captures
python3 benchmarks/latency.py --frames 200
python3 benchmarks/text-differential.py --baseline-modules .build/word-baseline/.build/modules
python3 benchmarks/curses-differential.py --operations 600 --seed 20261202
python3 benchmarks/lifecycle.py --cycles 1000 --seed 20261202
python3 benchmarks/lifecycle.py --cycles 1000 --seed 20261202 --mode stock
make test ZSH_BIN="$PWD/.build/zsh/Src/zsh"
```

Add `--modules .build/word-baseline/.build/modules` and a separate output
directory to collect baseline Callgrind profiles with the same fixture.
For `zprof`, stage the `zsh/zprof` module from the matching Zsh build and run
`components.py --trials 1 --frames 45 --workloads document form canvas
--zprof-dir .build/component-profiles`. The uninstrumented component run
provides timing comparisons.

To repeat the retained-document comparison, replace the `document` case body
in a scratch copy of `benchmarks/components.zsh` with the fragment below. Run
the changing cases with and without the first call, alternating their order
across trials. Use the same build and the same number of frames. Compare the
snapshot hash, terminal output hash and resource records between variants.

```zsh
# Extra work in the reflow-each-frame variant
zdraw-document-reflow "$columns" || return
local action=up
(( phase )) && action=down
zdraw-document-scroll "$rows" "$action" || return
zdraw-document sample 0 0 "$rows" "$columns" normal
```

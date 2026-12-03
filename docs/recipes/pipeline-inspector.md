# Follow a filename through a release manifest

Why is `./Guide/Quick Start.md` missing from the release? The inspector opens on
that source record. Press `l` once to see its normalized name and again to see
the filter's decision. Record #2 became `guide/quick-start.md`. Record #1 had
already claimed that destination. Press `w` to see the winning record and its
manifest output.

After the [normal build](../building.md), run the [example](../../examples/pipeline-inspector.zsh)
from the repository root.

```sh
.build/zsh/Src/zsh -df examples/pipeline-inspector.zsh
```

![Record 2 and its filter decision beside the original inventory in xterm](../pipeline-inspector/collision.png)

## Walk the records

The inventory has 12 example paths. Discovery assigns each a one-based ID.
Normalization strips one leading `./`, converts ASCII uppercase to lowercase
and replaces each space with a hyphen. The filter rejects names ending in `~`
and keeps the first eligible record for each destination. It emits eight IDs.
Two source records collided and two were backups.

| Key | Action |
| --- | --- |
| Left / Right or `h` / `l` | Follow the selected ID through Discover, Normalize and Filter. |
| Up / Down or `k` / `j` | Inspect an adjacent record at the same stage. |
| `d` | Toggle all source records or just the four dropped by the filter. Retain the selected ID when it belongs to the new group. |
| `w` | At a collision in Filter, follow the recorded owner ID into the full list. |
| Tab | Below 72 columns, switch between the source list and the stage detail. |
| `q` or Escape | Quit. |

At 38 columns the Filter detail keeps the original filename, normalized input,
output and reason together. Changing the viewer size preserves the selected ID,
stage and group. The layout requires 34 columns and 15 rows. The captures use
xterm 407 at 80×24 (`xterm-256color`) and 38×16 (`vt100`), DejaVu Sans Mono 11
and the matching Zsh 5.9.2 build on Linux.

![Record 2 at 38 columns with its original filename and the owner of the collision](../pipeline-inspector/narrow.png)

## Bring a selected filename back to Zsh

In an interactive Zsh with the Zsh Line Editor enabled, run the following from the repository root. Press Enter
on a record to put an editable `print` command at the next prompt. Review it and
press Enter to run it.

```zsh
word=$(.build/zsh/Src/zsh -df examples/pipeline-inspector.zsh --pick) &&
  print -rz -- "print -r -- $word"
```

Picking returns the **original** path, including for rejected records.
The viewer uses the controlling terminal for input and drawing. Standard output
receives one Zsh-quoted word on acceptance. Cancellation returns status 1 and
empty output. Record #4 exercises spaces, an apostrophe and brackets. The
example reads its bundled inventory and models manifest names in memory.
The `-r` in `print -rz` preserves the backslash quoting the apostrophe. An
interactive-shell check queued record #4, then verified that pressing Enter
passed the original filename as one argument.

## Compare the same task in a table

The three cooperating Zsh functions record IDs, intermediate values, decisions
and collision owners as they run. The same arrays feed the inspector and a
headless TSV export. This keeps two paths distinguishable even after they
normalize to identical text. A consumer of the final eight names alone cannot
recover the dropped records or their reasons.

```sh
.build/zsh/Src/zsh -df examples/pipeline-inspector.zsh --trace > .build/manifest.tsv
```

I compared the question “which records were dropped, and why?” on this export
in Nushell 0.100.1 and VisiData 3.3 with default configuration disabled. Both
returned IDs 2, 5, 8 and 9 with the same reasons.

- In Nushell, run `nu --no-config-file -c 'open .build/manifest.tsv | where decision == "dropped" | select id reason discover | explore'`. At 38 columns that field order showed all four reasons at once and clipped the filenames.
- In VisiData, open `vd --config /dev/null .build/manifest.tsv`. Use `z|` with `decision == 'dropped'`, then `"` to open the selected rows. I also replayed those operations in batch mode and checked the four exported rows. In the original column order the 38-column view required horizontal navigation to reach the reason.
- In the inspector, two stage moves from startup show record #2's transformation and rejection. One more key follows the collision to #1. The table views are useful for comparing all reasons at once. The inspector keeps one filename selected as the user follows it through the transformations.

These checks establish agreement on the answers. Human diagnostic speed remains
unmeasured. The experiment covers this one instrumented manifest builder.
Applications own their transformation rules, IDs and provenance.

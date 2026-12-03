"""Prepare the checked-in form recording and compare one fresh local replay."""
import sys
import unicodedata

import replay


# A private marker for a continuation column in the fixture's wide-cell readback.
CONTINUATION = '\x1f'


def frame_rows(frame):
    cells = iter(frame['cells'])
    for row in range(frame['rows']):
        line = []
        while len(line) < frame['columns']:
            y, x, glyph, *_ = next(cells)
            if (y, x) != (row, len(line)) or len(glyph) != 1 or not glyph.isprintable():
                raise ValueError('expected dense single-character form fixture')
            line.append(glyph)
            if unicodedata.east_asian_width(glyph) in ('W', 'F'):
                if next(cells)[:3] != [y, x + 1, glyph]:
                    raise ValueError('expected wide continuation readback')
                line.append(CONTINUATION)
        yield ''.join(line)


def event_label(event):
    kind = bytes.fromhex(event['type']).decode('ascii')
    payload = bytes.fromhex(event['text']).hex(' ')
    if kind == 'paste':
        phase = bytes.fromhex(event['phase']).decode('ascii')
        return f'paste {phase}' + (f'  {payload}' if payload else '')
    if kind == 'character':
        return {'0d': 'Enter', '09': 'Tab', '1b': 'Escape'}.get(payload, payload)
    if kind == 'resize':
        rows, cols = (bytes.fromhex(event[k]).decode('ascii') for k in ('rows', 'columns'))
        return f'resize {cols} x {rows}'
    return kind


def comparison(expected, actual):
    pairs = list(zip(expected, actual))
    for label, field in [('Frames', 'frame'), ('Events', 'events')]:
        changed = [str(i) for i, (a, b) in enumerate(pairs) if a[field] != b[field]]
        yield f'{label} match' if not changed else f'{label} differ at ' + ', '.join(changed)
    left, right = (obs[0]['context'] for obs in (expected, actual))
    fields = sorted(k for k in left.keys() | right.keys() if left.get(k) != right.get(k))
    yield 'Startup context matches' if not fields else 'Startup context differs'
    for k in fields:
        if k == 'features':
            before, after = (set(bytes.fromhex(c.get(k, '')).decode().split(',')) for c in (left, right))
            for prefix, names in [('+', after - before), ('-', before - after)]:
                yield from (f'  {prefix} {name}' for name in sorted(names))
        else:
            yield f'  changed: {k}'


def main():
    saved = replay.validate(replay.read_json(replay.ROOT / 'tests/recordings/form-resize.json'))
    try:
        live = replay.capture(saved['recipe'], saved['geometry'], saved['actions'])
    except (ValueError, OSError) as error:
        print('compare', 'Local replay unavailable', sep='\t')
        # Replay failures can contain child diagnostics. Keep them out of the
        # row protocol and report them before the viewer takes the terminal.
        print(f'Local form replay failed: {error}', file=sys.stderr)
    else:
        for line in comparison(saved['observations'], live['observations']):
            print('compare', line, sep='\t')
    for step, obs in enumerate(saved['observations']):
        action = saved['actions'][step - 1] if step else {}
        raw = bytes.fromhex(action.get('input_hex', '')).hex(' ')
        label = ' / '.join(map(event_label, obs['events'])) or 'Initial frame'
        print('step', step, label, raw or '-', sep='\t')
        if obs['frame']:
            for y, line in enumerate(frame_rows(obs['frame'])):
                print('row', step, y, line, sep='\t')


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, RuntimeError) as error:
        sys.exit(f'Cannot inspect the form recording: {error}')

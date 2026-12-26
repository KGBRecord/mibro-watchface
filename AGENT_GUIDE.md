# Making a watch face

For an AI agent working in this repo. The owner describes a face or sends a
picture; you deliver a preview, a dial zip and, after approval, the install.

## Stages

| Stage | Do | Output | Gate |
|---|---|---|---|
| 1. Look | Read the reference picture. List every element with position, size and colour. Straighten a tilted photo first | element list | none |
| 2. Sort | Decide per element: live data or static art | table of both | none |
| 3. Write | Copy `examples/hello/face.zig` to `faces/<name>/face.zig` | source | none |
| 4. Build | `node tools/face.mjs faces/<name>` | `face.json`, `preview.png`, zip | none |
| 5. Review | Open `preview.png`. Fix overlaps, clipping, off-centre and uneven spacing, rebuild. Check another time with `--time` | clean preview | none |
| 6. Show | Give the owner the preview and say what is static, mock or different from the reference | message | **owner approves** |
| 7. Install | `python3 tools/install.py faces/<name>/15413_1_dial.zip --approved` | face on the watch | owner sends a photo |

Never pass `--approved` unless the owner asked for this face to be installed.

## What a face can show

Live: hour (12 or 24), minute, second, day, month, weekday, AM/PM, steps,
calories, heart rate, SpO2, battery, temperature, step and calorie goal percent.
Forms: number, picture per weekday or month, hand, progress ring, animation,
a picture that climbs with the minute.

Not available: year, calendar events, notifications, tap actions. Say so
instead of faking them; static text is fine when the owner knows.

Limits: 360 x 360 round screen, 40 elements, 4 MB of pictures. The API is in
`tools/facekit.zig`; `examples/hello/face.zig` is the starting point.

## Setup

```
zig build
npm install
```

Needs Zig 0.17.1 (`ZIG` overrides the path), Google Chrome, and for installing:
`adb`, the Mibro Fit app and a paired
watch.

## Where things go

- `faces/<name>/`: your work, ignored by Git. It stays on the owner's machine.
- `examples/`: original faces only. Never commit recreations of other people's
  designs, logos or brand names.

Code changes follow `AGENTS.md`.

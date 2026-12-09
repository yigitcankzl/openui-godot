# Demo video

`video/demo.mp4` (about 1 minute, no audio, gitignored) is produced by `tools/demo_tour.gd` with Godot Movie Maker: a deterministic scripted run that uses recorded model output only (no network, no key).

```bash
tools/record_demo.sh
```

The script writes a temporary `override.cfg` (1920x1080 viewport, needed because Movie Maker takes its size from project settings), records `tools/demo_tour.gd` twice with Godot Movie Maker (`part=a`: tavern tour and live 2D segment, `part=b`: end card), captures a real editor session on its own Xvfb display with `ffmpeg -f x11grab` (replay mode, `OPENUI_EDITOR_REPLAY=1 OPENUI_EDITOR_DEMO=1`), and joins the segments with ffmpeg. Heavy steps run under `systemd-run --user` CPU/memory limits when available. Movie Maker is frame-locked, so slow software rendering does not affect the result.

## Shot list and voice-over (about 60 s)

| Time | Shot | Voice-over (draft) |
|---|---|---|
| 0:00-0:06 | Fade in at the tavern door, title "OpenUI for Godot", camera walks in. | "This is OpenUI for Godot: a pure-GDScript renderer for OpenUI Lang, so a model can build real game UI at runtime." |
| 0:06-0:11 | Walk to Mara, the innkeeper. | "Mara runs the tavern. Her quest board is an OpenUI surface in a SubViewport on a 3D quad." |
| 0:11-0:17 | Prompt panel, the question is typed: "What work do you have for me?" | "The player asks a question." |
| 0:17-0:27 | Camera closes on the board; quest cards stream in. | "The answer streams in as OpenUI Lang. Nodes are created once and reconciled as chunks arrive, so cards appear without rebuilding the screen." |
| 0:27-0:31 | Cursor moves to Accept and clicks; the card flips to Accepted. | "Accept is a Mutation that calls a tool registered from GDScript." |
| 0:31-0:36 | Camera swings to the cellar hatch: a glowing marker and label appear. | "The tool changes game state, and the world reacts: a quest marker at the cellar hatch." |
| 0:36-0:41 | Walk to Brom, the blacksmith; the question is typed. | "Brom sells gear." |
| 0:41-0:46 | Shop sign streams in on the counter. | "Same pipeline, a different persona and a different component set: items, prices, a health bar and gold." |
| 0:46-0:50 | Cursor clicks Buy on the Iron Sword; gold 120 to 60, slot shows Owned. | "Buy runs a Mutation, then re-runs the Queries, so gold and stock update live." |
| 0:50-0:57 | Live 2D example: a workout plan streams into a plain Godot Control scene. | "The same renderer works in an ordinary 2D app: no chat transcript, every answer becomes the canvas." |
| 0:57-1:04 | Editor dock: nodes selected, prompt sent, a tuning panel appears. | "And inside the Godot editor, a dock builds a panel for the selected nodes, with undo." |
| 1:04-1:10 | End card on a dimmed tavern: "OpenUI for Godot · pure GDScript · L1 59/59 · L2 12/12 · 50 Intelligent UI components". | "Pure GDScript, 59 of 59 and 12 of 12 conformance cases, and fifty components. Open source under MIT." |

Timestamps are approximate; align the voice-over against the final `video/demo.mp4` before recording audio.

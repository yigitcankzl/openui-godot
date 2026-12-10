# Demo video

`video/demo-v4.mp4` (about 60 s, 1280x720, H.264 + AAC, no voice-over) and `video/x-clip.mp4` (12 s) are produced by `tools/record_demo_v4.sh`. `video/` is gitignored; the tools are the source of truth.

```bash
tools/record_demo_v4.sh live     # one real model call, needs OPENUI_LLM_* in .env
tools/record_demo_v4.sh          # replay: no network, no key
```

## How it is recorded

- **Game footage** is Godot Movie Maker running `tools/demo_v4.gd` at 1280x720, 30 fps (a temporary `override.cfg` sets the viewport size, which Movie Maker reads from project settings). Movie Maker is frame-locked and writes the game's own theme sounds into the file; nothing is played on the speakers (`--audio-driver Dummy`).
- **Live call.** With `live`, the request is typed into the real `T` dialog and sent to the model in `.env`. A frame-locked recording runs slower than the wall clock, so `PacedTransport` in `demo_v4.gd` holds each HTTP event until the game clock reaches the moment it actually arrived: the stream on screen moves at its real speed, and the chip's "first object" time is the real latency. The raw arrival times are saved as a normal `.ouirec` under `examples/adventure/recordings/live/` (the take's recording is committed). Without `live` the newest matching recording is replayed and the chip and caption say REPLAY.
- **Die rolls.** The die is a real roll (seeded by the program). The capture applies the result with the adventure's table rule (`AdventureState.attack`: damage `4 + roll mod 3`) and writes the new HP back with `edit_part`, the call the inspector uses. In the shipped game a roll instead asks the model for the next beat; the capture keeps the take to one model call.
- **Theme switch.** `Y` is sent as a real key event; the capture checks that the program text is byte-identical before and after each switch.
- **Inspector and Bake.** The pointer clicks the inspector's real buttons with mouse events (Health minus three times, a model thumbnail, then **Bake .tscn**, which writes `res://baked/part_inspector_dungeon.tscn` with the host's stage).
- **Editor footage.** A real Godot editor on its own Xvfb display opens that baked scene (`OPENUI_WORLD_EDIT_DEMO=1` selects the first enemy), frames it with the editor's view keys, and clicks **Run Current Scene**; ffmpeg `x11grab` records it. The boot splash between the click and the running scene is cut.
- **Captions, key cues and the pointer** are drawn by `demo_v4.gd` over the game (a paper strip in the paper theme's Karla), not by the game UI. Over the editor footage the same strip is rendered to a transparent PNG (`part=caption`) and overlaid by ffmpeg.
- The script prints `V4_MARK <name> <seconds>` lines; `record_demo_v4.sh` cuts on them. Heavy steps run under `systemd-run --user` CPU/memory limits when available.

## Shot list (demo-v4)

| Time | Shot | Caption |
|---|---|---|
| 0:00-0:05 | Empty paper book; `T` opens the storyteller dialog; the request is typed and sent. Chip: `LIVE · qwen3-next-80b-instruct`. | `T` Ask for a scene |
| 0:05-0:15 | The stream slip writes OpenUI Lang as it arrives (first chunk 1.2 s, last 9.8 s); each enemy, the die and the line fold up as their statements complete. Chip: first object 5.4 s. | Live model writes OpenUI Lang · Each statement becomes a Godot node |
| 0:15-0:25 | Two rolls (16, then 6): Marsh Warden flinches, then tears in half at 0 HP. | Roll: the game's rules apply it |
| 0:25-0:33 | `Y`: paper → sci-fi → dungeon; the program text on the left is unchanged. | `Y` Same OpenUI Lang · new theme |
| 0:33-0:45 | Part inspector on Reed Stalker: Health 8 → 5, model minion → mage; the statement highlights the changed argument. Bake .tscn. | Edits write OpenUI Lang · Bake to a real .tscn |
| 0:45-0:53 | The baked `.tscn` in the Godot editor (scene tree, viewport), then Run Current Scene. | Bake to a real .tscn · Run the baked scene |
| 0:53-1:00 | Paper end card: title, `git clone https://github.com/yigitcankzl/openui-godot`, 59/59 L1 · 12/12 L2 conformance, @openuidev. | |

The 2026-12-10 take used the request "Two skeleton knights hold a glass bridge. Roll to strike."; its stream is `examples/adventure/recordings/live/20261210T201952_free-skeleton-knights-hold-glass.ouirec` (an earlier rehearsal call is kept next to it). The enemy names come from the game state the host sends with the request.
Times move with how fast the model streams; the take is not sped up or cut before the editor.

## X clip (x-clip.mp4)

`tools/demo_v4.gd -- part=xclip` replays the take's recording (chip: REPLAY): 0-3 s the end of the paper stream, 3 s `Y` → sci-fi, 7 s `Y` → dungeon, 10-12 s the end card with the repo URL and @openuidev.

## Checking a render

```bash
ffmpeg -i video/demo-v4.mp4 -vf "fps=1/2,scale=640:-1,tile=4x8" -frames:v 1 /tmp/sheet.jpg
ffmpeg -i video/demo-v4.mp4 -af volumedetect -f null -
```

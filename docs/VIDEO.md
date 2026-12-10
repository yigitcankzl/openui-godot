# Demo video

`video/demo-v5.mp4` (60.5 s, 1280x720, H.264 + AAC, no voice-over) and `video/x-clip-v5.mp4` (12 s) are the current cut, made by `tools/record_demo_v5.sh`. v5 is a re-cut of v4: the opening (the one real model call) is reused from `video/demo-v4.mp4`, because a live take cannot be re-rendered; everything after the Bake click is new footage. `video/` is gitignored; the tools are the source of truth.

```bash
tools/record_demo_v4.sh live     # v4: one real model call, needs OPENUI_LLM_* in .env
tools/record_demo_v5.sh          # v5: re-cut of video/demo-v4.mp4 plus new shots; no network, no key
```

## demo-v5 shot list

| Time | Shot | Caption |
|---|---|---|
| 0:00-0:03.5 | v4 footage: `T` opens the dialog, the request is typed (typing shown at 2x) and sent. Chip: `LIVE · qwen3-next-80b-instruct`. | `T` Ask for a scene |
| 0:03.5-0:42.4 | v4 footage, untouched: the live stream inks into the slip and folds into parts (chip: first object 5.4 s, the real latency), two rolls, `Y` paper → sci-fi → dungeon, the inspector edits Reed Stalker (Health 8 → 5, minion → mage), Bake .tscn. | Live model writes OpenUI Lang · Each statement becomes a Godot node · Roll · `Y` Same OpenUI Lang · Edits write OpenUI Lang · Bake to a real .tscn |
| 0:42.4-0:48.8 | New: the baked `part_inspector_dungeon.tscn` in the Godot 4.7 editor. The scene tree reads `BakedWorld / Area_root / Enemy_stalker / Model / Rig / Skeleton_Mage / IdleLoop`, `Hitbox`, `MiniBase`, `Nameplate`; only the dungeon stage is baked. The pointer selects `Enemy_stalker`, the view frames it, then Run Current Scene. No Output red dot, no Debugger badge. | A real .tscn with readable nodes |
| 0:48.8-0:52.1 | New: the baked scene running in the editor's Game view; the minis idle-animate (`IdleLoop`). | Run the baked scene |
| 0:52.1-0:57.5 | New: the panel path. The Live 2D example streams the recorded `examples/live_2d/recordings/sales.oui` (chip: `recorded`) into Control nodes: Title, a Grid of three KPI Cards, a labelled bar Chart, a Table; the X-ray shows the OpenUI Lang beside it. | Standard OpenUI components → Godot Controls |
| 0:57.5-1:00.5 | Paper end card (3 s): title, `git clone https://github.com/yigitcankzl/openui-godot`, 59/59 L1 · 12/12 L2 conformance, @openuidev. | |

### What v5 changes in the v4 footage, and nothing else

The cuts were found with `mpdecimate`/`scdet` on `demo-v4.mp4` and are listed in `record_demo_v5.sh`:

- 0.0-0.3 s of the static opening frame is dropped.
- The request being typed (1.4-3.5 s in v4) plays at 2x. Typing is the capture's scripted input, not model output.
- 0.85 s (4.90-5.75 s in v4) is cut: frames that are byte-identical while the request is in flight, before the first chunk arrives. The chip's "first object 5.4 s" is the real time from the take and is not changed; on screen the wait from the click to the first part is 0.85 s shorter than that.
- From the first chunk to the Bake click (5.75-44.62 s in v4) the footage is not cut, sped up or re-timed.

### How the new shots are made

- **Bake.** `record_demo_v5.sh` replays the take's committed recording (`examples/adventure/recordings/live/20261210T201952_free-skeleton-knights-hold-glass.ouirec`) through `tools/demo_v4.gd part=main source=replay`: same request, same seeded rolls (16, 6), same inspector clicks, so the inspector's own Bake button writes `res://baked/part_inspector_dungeon.tscn` with the current baker (readable names, active theme stage only, idle autoplay). Only the `.tscn` from that run is used.
- **Editor.** A real editor on its own Xvfb display. Before it opens, the script writes the editor's per-scene folding file so Scenery, Enemy_warden, Hitbox, MiniBase, Nameplate, Dice_dice and Say_say start folded, and sets `run/main_run_args` in a temporary copy of `project.godot` so the game the editor runs gets `--audio-driver Dummy --rendering-method forward_plus --rendering-driver vulkan`. Forward+ matches the rest of the dungeon footage. The project default, Compatibility, prints a V-Sync warning into the Debugger under Xvfb's software GL. `XMODIFIERS=@im=none` stops Xvfb's missing input method from adding an X11 warning. xdotool clicks the `Enemy_stalker` row, frames it (`W`, `F`, wheel), and clicks Run Current Scene. The editor shot ends on the frame before the editor switches to the Game tab, and the boot splash is cut. `project.godot` is restored afterwards.
- **Panel path.** `tools/capture_panel.gd` (the README panel GIF capture) under Movie Maker at 1600x900, scaled to 720p. `sales.oui` is stored untimed, so it is replayed as token-sized chunks at a fixed rate. That pacing is the only staged part, and the chip says `recorded`.
- **Captions** are the v4 paper strip (`demo_v4.gd part=caption`) overlaid by ffmpeg. They sit over empty viewport, wall or canvas, and stay clear of the chip, the stream slip and the parts.
- **Audio.** The game's own sounds from the v4 take, plus a quiet music bed under the whole video so the second half isn't silent. The bed is `tools/make_music_bed.py`: an original loop generated by the script (A minor - F - C - G pad, plucked arpeggio, 84 BPM). There is no third-party audio and no license to track. `asset-staging/audio` only has CC0 Kenney sound effects and no music. In the mix the bed is low-passed and normalised to about -31 LUFS, roughly 10 LU under the effects. Then a limiter at -1 dBFS. The whole mix measures about -28 LUFS with no silent stretch, max -1.7 dBFS.

## X clip v5 (x-clip-v5.mp4)

`tools/demo_v5.gd -- part=xclip5` replays the take's recording in paper (chip: `REPLAY · qwen3-next-80b-instruct`, caption "A recorded live answer streams in"). The clip opens 5 s before the stream ends, on the empty table with the slip inking. The first part folds up at about 0:00.5, the rest by 0:05, `Y` → sci-fi at about 0:05.4, `Y` → dungeon at about 0:07.7, and the end card with the repo URL and @openuidev runs 0:10-0:12. The same music bed plays under it.

# Demo video v4 (previous cut)

`video/demo-v4.mp4` (about 60 s) and `video/x-clip.mp4` (12 s) are produced by `tools/record_demo_v4.sh`.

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
ffmpeg -i video/demo-v5.mp4 -vf "fps=1/2,scale=640:-1,tile=4x8" -frames:v 1 /tmp/sheet.jpg
ffmpeg -i video/demo-v5.mp4 -af volumedetect -f null -
```

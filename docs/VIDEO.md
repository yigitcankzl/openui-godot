# Demo video

`video/demo-v7.mp4` (62.8 s, 1280x720, H.264 + AAC, no voice-over) and `video/x-clip-v7.mp4` (12 s) are the current cut, made by `tools/record_demo_v7.sh` and `tools/demo_v7.gd`. v7 opens on a 3-second hook: the finished scene in dungeon, paper and sci-fi under "One model answer. Three game worlds." Then comes a new live take that starts in dungeon (the adventure's default theme), with the Bake in dungeon and `Y` → paper → sci-fi at the end. The editor, Game view, panel path, end card and music bed are shot as in v6. `video/` is gitignored; the tools are the source of truth.

```bash
SOURCE=live STEPS=take tools/record_demo_v7.sh   # v7 take: one real model call, needs OPENUI_LLM_* in .env
tools/record_demo_v7.sh                          # every other v7 step and the assembly; no network, no key
tools/record_demo_v6.sh                          # v6 (paper opening, 72 s)
tools/record_demo_v5.sh                          # v5: re-cut of video/demo-v4.mp4 plus new shots
tools/record_demo_v4.sh live                     # v4: one real model call
```

## demo-v7 shot list

The take is one continuous Movie Maker recording of `tools/demo_v7.gd part=main7 source=live`. Request: "Two skeleton knights guard a stone bridge by a campfire and a ruined tower. Roll to strike." Model: `qwen3-next-80b-instruct` (the OpenAI-compatible endpoint in `.env`). First chunk 0.91 s after the request, first object (the bridge) 2.7 s on the chip, last chunk 19.2 s; 307 chunks. The stream is committed as `examples/adventure/recordings/live/20261211T160850_free-skeleton-knights-guard-stone.ouirec`. The answer has three scenery props with their own names: `bridge = Prop("bridge", "Stone Bridge", "scenery")`, `tower = Prop("tower", "Ruined Tower", "scenery")`, `campfire = Prop("campfire", "Smoldering Campfire", "scenery")`. It also has two enemies, the die and the Say.

| Time | Shot | Caption |
|---|---|---|
| 0:00-0:03.0 | Hook: the take's recording replayed to the finished scene, 1 s each in dungeon, paper and sci-fi (hard cuts). The chip reads `REPLAY · qwen3-next-80b-instruct`. The Say's subtitle is hidden for these frames, and the title sits in its place. | One model answer. Three game worlds. (bottom) |
| 0:03.0-0:05.9 | The live take, in dungeon: `T` opens the storyteller dialog, and the request is typed (shown at 3x) and sent. Chip: `LIVE · qwen3-next-80b-instruct`, then "waiting for first object". | `T` Ask for a scene |
| 0:05.9-0:25.3 | The live stream inks into the dungeon scroll. The bridge, the tower and the campfire rise on the scenery anchor (chip: first object 2.7 s, the real latency), then Fen Castellan, Keep Skirmisher, the die and the Say. | Live model writes OpenUI Lang · Each statement becomes a Godot node (bottom centre, gone when the Say's subtitle arrives) |
| 0:25.3-0:34.9 | The strip tucks away as it does in the game, and the camera frames every part. Two rolls (18, then 11) under the table rule: Fen Castellan flinches, then tears at 0 HP. | Roll: the game's rules apply it |
| 0:34.9-0:41.6 | Part inspector on Keep Skirmisher: Health 4 → 1, model minion → mage, and the statement highlights the changed argument. Bake .tscn (click at about 0:40.6). | Edits write OpenUI Lang · Bake to a real .tscn |
| 0:41.6-0:47.7 | `Y` → paper (the CC0 models as ink cut-outs) → sci-fi (holograms in the cargo bay). The edited program is byte-identical in each. | `Y` Same OpenUI Lang · new theme |
| 0:47.7-0:53.5 | The baked `part_inspector_dungeon.tscn` in the Godot 4.7 editor. Tree: `BakedWorld / Scenery / Area_root / CameraFocus_focus, Prop_bridge, Prop_tower, Prop_campfire, Enemy_foe_a, Enemy_foe_b / Model / Rig / Skeleton_Mage ...`. The pointer selects `Enemy_foe_b`, the view frames it, then Run Current Scene. No Output red dot, no Debugger badge. | A real .tscn with readable nodes |
| 0:53.5-0:56.0 | The baked scene running in the editor's Game view. | Run the baked scene (bottom, clear of the tower's name) |
| 0:56.0-1:00.0 | The panel path: Live 2D streams the recorded `sales.oui` (chip: `recorded`) into Controls. | Standard OpenUI components → Godot Controls |
| 1:00.0-1:02.8 | Paper end card: title, `git clone https://github.com/yigitcankzl/openui-godot`, 59/59 L1 · 12/12 L2 conformance (re-run with `tests/run_conformance.gd` on 2026-12-11), @openuidev. | |

### What v7 cuts and shortens

In the assembly (`record_demo_v7.sh`, on the take's own `V4_MARK` lines):

- 0.0-0.3 s of the static opening frame is dropped.
- The request being typed (1.33-4.37 s in the take) plays at 3x. Typing is the capture's scripted input, not model output.
- The wait for the first chunk would be cut down to 1.0 s on screen, but the first chunk came 0.9 s after the click, so nothing is cut there.
- From the first chunk to the end of the sci-fi switch (5.77-47.03 s in the take) the footage is not cut, sped up or re-timed. The stream on screen moves at the speed it arrived (`PacedTransport`).
- The take's last 0.4 s (a hold after the caption fades) is dropped.

In the capture script, before the take was shot, `demo_v7.gd` uses shorter scripted pauses than `demo_v4.gd`. These are the capture's own timing; the model's output is never touched:

| Pause | v4/v6 | v7 |
|---|---|---|
| hold after the stream ends | max(2.4 s, until 14.5 s) | 1.0 s |
| after a roll that does not kill / that kills | 1.0 s / 2.2 s | 0.5 s / 0.9 s |
| inspector open → first edit | 0.9 s | 0.4 s |
| between Health clicks / after them | 0.3 s / 1.2 s | 0.15 s / 0.6 s |
| after the model swap / after Bake | 2.0 s / 1.8 s | 0.8 s / 0.7 s |
| after a theme switch | 0.9-1.2 s | 0.2-0.5 s |

The panel path is 4.0 s and the Game view 2.5 s (4.8 s and 2.8 s in v6).

### Captions and labels

The dungeon camera slides right while the stream strip is up, which puts tall scenery's place names (here "Ruined Tower") at the top of the frame. So while the answer streams, the caption sits bottom centre over the empty table, and it leaves when the Say's subtitle arrives. Later dungeon captions sit left of centre, at x 600; paper and sci-fi keep v6's top centre. The X clip uses the same rule. Place names now read as words in every theme: before this branch, only the dungeon split CamelCase labels; the paper and sci-fi skins now use `Prop.label_words()` too, and `tests/prop_smoke.gd` checks all three.

### Live calls

Five real model calls were made for v7, the cap. Rehearsals replayed a hand-written stand-in recording that was never committed.

1. "Two skeleton knights hold a stone bridge over a river, a campfire and an old tower behind them. Roll to strike." A 32.9 s stream with inline Actions; three props all under the id `scenery`, so each replaced the one before. Not used.
2. "Two skeleton knights guard a stone bridge by a campfire and a ruined tower. Roll to strike." A clean answer with three props, but in that take the top-centre caption covered "Ruined Tower" during the stream. The captions are drawn into the take, so the fix (bottom captions while streaming) needed a new take. Not used.
3. The same request: two props (no bridge), written after the Say. Not used.
4. "By a campfire and a ruined tower, two skeleton knights guard a stone bridge. Roll to strike." `root` lists only the bridge, so the tower and the campfire never render. Not used.
5. The request from call 2 again: the take above, used.

Only the used take's recording is committed.

### How the other shots are made

- **Hook.** `demo_v7.gd part=hook` replays the take's recording to the end in dungeon, then holds it in dungeon, paper and sci-fi; each hold starts after the theme's build-up animation. The assembly takes 1 s from each hold, starting 0.15 s after the hold's mark.
- **Editor and Game view.** As in v6. The folding file comes from the baked `.tscn`, and the enemy's row is computed from its index under `Area_root`.
- **Audio.** The mix measures -26.0 LUFS integrated, LRA 12.1 LU, peak -1.4 dBFS, with no stretch under -50 dB longer than 1 s. The X clip measures -25.1 LUFS with a peak of -1.1 dBFS.

## X clip v7 (x-clip-v7.mp4)

`tools/demo_v7.gd -- part=xclip7` replays the take's recording in dungeon (chip: `REPLAY · qwen3-next-80b-instruct`). The caption "A recorded live answer streams in" sits bottom centre while the answer streams. The clip opens 5 s before the stream ends, with the bridge, the tower and the campfire standing and the enemies rising. Timing:

- `Y` → paper at about 0:05.5.
- `Y` → sci-fi at about 0:08.3.
- The end card runs 0:10.7-0:12.

# Demo video v6 (previous cut)

`video/demo-v6.mp4` (72.1 s) and `video/x-clip-v6.mp4` (12 s) were made by `tools/record_demo_v6.sh`. v6 opened in paper; the adventure now opens in dungeon, so the v6 driver still sets paper itself.

## demo-v6 shot list

The take is one continuous Movie Maker recording of `tools/demo_v6.gd part=main source=live` (the v4 driver with the v6 request). Request: "Two skeleton knights guard a stone bridge beside a campfire. Roll to strike." Model: `qwen3-next-80b-instruct` (the OpenAI-compatible endpoint in `.env`). First chunk 0.73 s after the request, first object (the bridge `Prop`) 3.0 s, last chunk 21.0 s; 296 chunks. The stream is committed as `examples/adventure/recordings/live/20261211T112957_free-skeleton-knights-guard-stone.ouirec`. The answer has two scenery props, `bridge = Prop("bridge", "StoneBridge", "scenery")` and `fire = Prop("campfire", "WarmGlow", "scenery")`, two enemies, the die and the Say.

| Time | Shot | Caption |
|---|---|---|
| 0:00-0:03.7 | `T` opens the storyteller dialog, the request is typed (typing shown at 2x) and sent. Chip: `LIVE · qwen3-next-80b-instruct`, then "waiting for first object". | `T` Ask for a scene |
| 0:03.7-0:24.9 | The live stream inks into the slip; the bridge and the campfire pop up as paper cut-outs on the scenery anchor (chip: first object 3.0 s, the real latency), then Fen Castellan, Keep Skirmisher, the die and the Say. | Live model writes OpenUI Lang · Each statement becomes a Godot node |
| 0:24.9-0:36.1 | Two rolls (18, then 11) under the table rule: Fen Castellan flinches, then tears at 0 HP. | Roll: the game's rules apply it |
| 0:36.1-0:43.5 | `Y` paper → sci-fi (holographic bridge and campfire scans) → dungeon (miniature bridge and campfire on the tavern table); the program text is byte-identical. | `Y` Same OpenUI Lang · new theme |
| 0:43.5-0:55.0 | Part inspector on Keep Skirmisher: Health 4 → 1, model warrior → mage, the statement highlights the changed argument; Bake .tscn (click at about 0:53.7). | Edits write OpenUI Lang · Bake to a real .tscn |
| 0:55.0-1:01.5 | The baked `part_inspector_dungeon.tscn` in the Godot 4.7 editor. The tree reads `BakedWorld / Scenery / Area_root / CameraFocus_focus, Prop_bridge, Prop_fire, Enemy_foe_a, Enemy_foe_b / Model / Rig / Skeleton_Mage / IdleLoop`. The pointer selects `Enemy_foe_b`, the view frames it, then Run Current Scene. No Output red dot, no Debugger badge. | A real .tscn with readable nodes |
| 1:01.5-1:04.3 | The baked scene running in the editor's Game view: the bridge, the campfire and the idling minis. | Run the baked scene |
| 1:04.3-1:09.1 | The panel path: Live 2D streams the recorded `sales.oui` (chip: `recorded`) into Controls. | Standard OpenUI components → Godot Controls |
| 1:09.1-1:12.1 | Paper end card: title, `git clone https://github.com/yigitcankzl/openui-godot`, 59/59 L1 · 12/12 L2 conformance (re-run with `tests/run_conformance.gd` on 2026-12-11), @openuidev. | |

### What v6 cuts in the take, and nothing else

`record_demo_v6.sh` cuts on the take's own `V4_MARK` lines (`typing`, `typed`, `ask`, `first_chunk`, `baked`, printed by `demo_v4.gd`):

- 0.0-0.3 s of the static opening frame is dropped.
- The request being typed (1.63-4.17 s in the take) plays at 2x. Typing is the capture's scripted input, not model output.
- The wait for the first chunk would be cut down to 1.0 s on screen, but in this take the first chunk came 0.7 s after the click, so nothing is cut there.
- From the first chunk to the Bake click (5.77-55.4 s in the take) the footage is not cut, sped up or re-timed. The stream on screen moves at the speed it arrived (`PacedTransport`).
- The take ends 1.2 s after the Bake click; the last 0.57 s of the post-Bake hold is dropped.

The cut is 72 s rather than about 60 s because this answer streamed for 20.3 s (the v4 answer took 8.6 s). Under the rule above, the only places to save time are outside the take: the Game view (2.8 s) and the panel path (4.8 s) are shorter than in v5.

### Live calls

Three real model calls were made for v6, no other calls (rehearsals replayed a hand-written stand-in recording that was never committed):

1. "Two skeleton knights hold a stone bridge over a river. Roll to strike." One prop only (`Prop("river")` under the id `bridge`), not used.
2. "... over a river, a ruined tower behind them. ..." Three props, but all under the same id `bridge`, so each replaced the one before; not used.
3. The take above, used.

The two unused recordings are not committed, so the game's replay matching never picks them.

### How the other shots are made

As in v5 (below), with two changes. The editor's per-scene folding file is now built from the baked `.tscn`: the theme stage (`Scenery`) and every part except the inspected enemy start folded, and so do that enemy's Hitbox, MiniBase and Nameplate. The script clicks that enemy's row from its index under `Area_root` (scene tree rows at y = 104 + 17 * row at 1280x720). The game sounds are normalised to -20 LUFS before the music bed (v5 inherited v4's normalised track). The mix measures -27.4 LUFS integrated, LRA 7.4 LU, peak -1.4 dBFS, and has no stretch under -50 dB longer than 1 s. The bed is generated 80 s long.

### X clip v6 (x-clip-v6.mp4)

`tools/demo_v6.gd -- part=xclip5` replays the take's recording in paper (chip: `REPLAY · qwen3-next-80b-instruct`, caption "A recorded live answer streams in"). The clip opens 5 s before the stream ends, with the bridge and the campfire already standing and the enemies folding up. `Y` → sci-fi at about 0:05.4, `Y` → dungeon at about 0:08.0, and the end card runs 0:10.2-0:12. Same music bed. It measures -23.3 LUFS.

# Demo video v5 (previous cut)

`video/demo-v5.mp4` (60.5 s) and `video/x-clip-v5.mp4` (12 s) are made by `tools/record_demo_v5.sh`. v5 is a re-cut of v4: the opening (the one real model call) is reused from `video/demo-v4.mp4`, because a live take cannot be re-rendered; everything after the Bake click is new footage.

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

### X clip v5 (x-clip-v5.mp4)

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
ffmpeg -i video/demo-v7.mp4 -vf "fps=1/2,scale=640:-1,tile=4x8" -frames:v 1 /tmp/sheet.jpg
ffmpeg -i video/demo-v7.mp4 -af volumedetect -f null -
```

# Demo video

`video/demo-v11-final2.mp4` (66 s, 1920x1080 30 fps, H.264 crf 14 + AAC 192k, music only) and `video/x-clip-v11-final2.mp4` (12 s) are the current cut, made by `tools/record_demo_v11.sh` and the Remotion composition in `tools/demo_v11/`. v11 keeps the v10 look and the v10c music and re-cuts the story after a judge review: the pitch and both names in the first five seconds, a longer settled sci-fi world, a Playground beat with the upstream default library, shorter integrations with their OpenUI Lang beside them, a legible scene tree and numbers on the end card. The footage is recorded on the papercraft paper theme, the hologram sci-fi theme and the calm build and Y switch (in-place reskin with a 0.42 s cross-fade). final2 adds the calm layout (props never move once placed) and replaces the menu-panel integrations with the in-game beat: each game builds its own objects from a streamed answer. The first v11 render (`demo-v11.mp4`) was a draft on the earlier art; `demo-v11-final.mp4` had the panel integrations. Every game shot is a native 1920x1080 replay render. No model is called. `video/` is gitignored; the tools are the source of truth.

`video/demo-v10c.mp4` (63 s, 1920x1080 30 fps, H.264 crf 14 + AAC 192k, music only) and `video/x-clip-v10c.mp4` (12 s) were the previous cut (v10c is the v10b picture, stream-copied, with a new game-trailer music track), made by `tools/record_demo_v10.sh` and the Remotion composition in `tools/demo_v10/`. v10 tells the v9 story in the grammar of a calm product film, in its own palette: a deep navy backdrop with a drifting dot grid, a soft Godot-blue (#478cbf) glow and light text; one thing on screen at a time, words that resolve out of a blur one by one, the request typed into a floating pill that grows into the game window, spring entrances with a small overshoot, a slow camera push on every floating card, sideways swipes with motion blur between games, and cross-blurs instead of cuts. There are no captions over the game footage. Every game shot is a native 1920x1080 replay render (the v9 steps) and is only ever shown at or below 1:1. No model is called. `video/` is gitignored; the tools are the source of truth.

```bash
tools/record_demo_v11.sh                         # v11 final: footage (adds the Playground take), Remotion install, render, music, mix
VO_DIR=<folder with vo2/> STEPS="music mix" tools/record_demo_v11.sh   # v11-final2 with a voice-over (-> demo-v11-vo.mp4) (vo2/<key>.wav from openai-fm/level.sh; tools/mix_vo.py ducks the music 7 dB)
tools/record_demo_v10.sh                         # v10c: footage, Remotion install (npm, outside the repo), render, music, mix
STEPS="render mix" tools/record_demo_v10.sh      # re-render the motion over the existing footage in $WORK
tools/record_demo_v9.sh                          # v9: every step but vo; no network, no key
VO_DIR=<folder with vo2/> STEPS=vo tools/record_demo_v9.sh   # drop the voice-over in (vo2/<key>.wav: openai.fm + level.sh)
SKIP_SETUP=1 SYNC=1 RES=1920x1080 LEAD=1.2 SHOTS=0 OUT=<dir> tools/record_integration_clips.sh <game>   # one game clip at 1080p
tools/record_demo_v8.sh                          # v8 (64 s, re-cut of the v7 take)
SOURCE=live STEPS=take tools/record_demo_v7.sh   # v7 take: one real model call, needs OPENUI_LLM_* in .env
tools/record_demo_v7.sh                          # every other v7 step and the assembly
tools/record_demo_v6.sh                          # v6 (paper opening, 72 s)
tools/record_demo_v5.sh                          # v5: re-cut of video/demo-v4.mp4 plus new shots
tools/record_demo_v4.sh live                     # v4: one real model call
```

## In-game beat: the answer becomes game objects (v11 "Builds inside your game.")

The integration panels only show menus; the world beat shows the same idea inside each game: a hand-authored OpenUI Lang answer (each overlay says "HAND-AUTHORED REPLAY", not a model call) streams through `OpenUISceneRenderer` and the game's own objects appear line by line. Record each at 1080p (one Godot at a time):

```bash
SKIP_SETUP=1 SYNC=1 BEAT=world RES=1920x1080 UI_SCALE=1.5 LEAD=0.6 SHOTS=0 OUT=<dir> tools/record_integration_clips.sh Starter-Kit-City-Builder
SKIP_SETUP=1 SYNC=1 BEAT=world RES=1920x1080 LEAD=0.6 SHOTS=0 OUT=<dir> tools/record_integration_clips.sh tps-demo
SKIP_SETUP=1 SYNC=1 BEAT=world RES=1920x1080 LEAD=0.6 SHOTS=0 OUT=<dir> tools/record_integration_clips.sh godot-open-rpg
```

Each writes `<dir>/<game>-world.mp4` (add `SHEET=path.jpg` for a 10 fps contact sheet). Timings at 1x from the clip start, LEAD=0.6:

| Game | Program | What happens | Use |
|---|---|---|---|
| City builder | `east_end.oui` (15 lines) | Empty land east of the sample town; the overlay types the answer from 0.6 s; Main Street extends at 1.3 s, the side lane snaps into a T junction at 1.5 s, houses, garage, parks and fountain pop in with -$ labels until 3.6 s; the HUD goes $5860 → $4930; the camera pushes in slowly. | 0.6-4.6 s (4 s), or 1.0-4.0 s |
| TPS demo | `ambush.oui` (10 lines) | Cargo hall from the west, slightly above; a white key and a cyan fill light stick light the floor from 1.3 s with a small red accent behind, a container, crates, gas tanks and a barrel drop in with a short cyan rim pulse each, then three red robots pop in (two in front, one between them behind) by 3.4 s and idle-aim. | 1.0-4.5 s |
| Open RPG | `market_day.oui` (7 lines) | The town square; Bram, Mira and Rowan appear on their cells from 1.4 s, then the chest, a coin purse and a key; at 3.6 s Mira's interaction runs and her streamed line types into the town's own dialogue box (done by about 5.0 s). | 1.0-5.0 s, or 2x from 0.6 s |

In play (no env), press **P** in any of the three integration scenes to replay the answer; the TPS robots then come for the player.

## demo-v11 shot list

Same type, palette, mascot and motion as v10 (below). `tools/demo_v11/src/timeline.ts` holds the timeline; the music cues (section starts, keycap presses, swipes) are computed from it, so picture and music cannot drift apart.

| Time | Shot | Source |
|---|---|---|
| 0:00-0:05.0 | "OpenUI Lang → native Godot nodes" over one floating card: the same scene settled in dungeon (1.5 s), paper (1.7 s) and sci-fi (1.8 s), cross-blurred. | `part=worlds`, 1x: `y_paper` - 1.6 s, `y_paper` + 0.7 s, `y_scifi` + 0.7 s (each theme switch has settled by then) |
| 0:04.9-0:07.9 | A "PLAYER" tag over the pill; the v7 request is typed in 2.0 s; Enter. | composition; the text is `PROMPT_V7` from `tools/demo_v7.gd` |
| 0:07.9-0:17.3 | The pill grows into the game window; the dungeon builds as the recorded live answer streams in. Label: "replay of a live answer · qwen3-next-80b-instruct · 2.2×". | take from Ask + 0.15 s to 1.5 s after `stream_done`, at **2.2x** (printed under the card) |
| 0:17.3-0:26.3 | "Same answer. Any world.": `Y` dungeon → paper → sci-fi; each world holds at least 1.5 s settled (dungeon 1.6 s, paper 3.5 s, sci-fi 2.5 s). | `part=worlds`, 1x, from `y_paper` - 1.6 s |
| 0:26.3-0:31.8 | "Menus too.": `B` opens Brom's Stall, Buy, `Y`. The card opens just after B, as the stall streams in (no empty table). | `part=menus`, 1x, from `shop` + 0.45 s |
| 0:31.8-0:40.5 | "Any OpenUI answer.": the Playground streams the upstream default-library KPI and product cards (@openuidev/react-ui, MIT) into native Controls at its default 16 characters, 60 chunks/s; `Y` three times (Dark → Parchment → Paper card → Sci-fi glass). Corner tag "82/82 default library". | `tools/demo_v11_playground.gd`, 1x, from Stream - 0.6 s |
| 0:40.5-0:51.7 | "Builds inside your game.": each game builds its own objects as a hand-authored OpenUI Lang answer streams through `OpenUISceneRenderer` (the game's overlay shows the program and says "HAND-AUTHORED REPLAY"): City Builder (Main Street east, houses, park, fountain, $5860 → $4930), Open RPG (Bram, Mira, Rowan, chest, coins, key; Mira's line types into the town's dialogue box), TPS demo (lights, cover, three robots), 3.5 s each. Labels say "hand-authored replay". | `record_integration_clips.sh BEAT=world SYNC=1` at 1920x1080 (see "In-game beat"), 1x, from 0.6 / 1.4 / 1.0 s |
| 0:51.7-0:59.3 | "Every part is a Godot node.": the part inspector (3.5 s), then the baked scene in the Godot editor (3.8 s), zoomed on the scene tree so its rows read at about 20 px. | take from `model_swapped` - 1.6 s; editor capture from 0.4 s, shown at about 1.5x of its native size |
| 0:59.3-1:01.3 | "Text in. World out." | composition |
| 1:01.3-1:05.7 | The d20, "OpenUI for Godot", the repo URL, "71/71 conformance · 82/82 default library · 1 MB core addon" (README), @openuidev. | composition |

### What is sped up, cut or hand-authored

- The build is shown at 2.2x (printed under the card); everything else is 1x.
- The cold open cuts between three moments of one recording (each world after its switch has settled); the worlds beat shows the switches themselves.
- The menus and the three in-game answers are hand-authored programs (the games' overlays and the labels say so).
- The editor shot is enlarged past 1:1 (about 1.5x) so the scene tree is legible.
- The in-game clips are recorded with `SYNC=1`: this checkout's core addon and integration files are copied into the game clones first.

### X clip (12 s)

"OpenUI Lang → native Godot nodes" over dungeon → sci-fi (2.2 s) → the dungeon building at **3x** → "Builds inside your game." with the city builder building Main Street east (hand-authored replay) → the d20 logo with the numbers.

## demo-v10 shot list

Type is Geist and Geist Mono (OFL, from the `geist` npm package). The mascot is a d20 drawn for the film in Godot blue. Cards carry black depth shadows plus a faint blue rim so they lift off the dark backdrop. (The first v10 cut, `demo-v10.mp4`, used a warm cream palette; it read too close to the reference film and was replaced.) Small mono labels under the cards name what each card shows and say when it is a replay; the game footage keeps its own chips.

| Time | Shot | Source |
|---|---|---|
| 0:00-0:02.2 | "A model answers in text." resolves word by word next to the d20, then blurs out. | composition |
| 0:02-0:06.1 | A floating pill: the v7 request is typed into it with a block cursor; the pill grows a line; Enter presses it. | composition; the text is `PROMPT_V7` from `tools/demo_v7.gd` |
| 0:06.1-0:17.3 | The pill grows into the game window and the dungeon builds as the recorded live answer streams in, under a slow push-in (1300 → 1640 px wide). Label: "replay of a live answer · qwen3-next-80b-instruct · 1.8×". | take (`demo_v9.gd part=main7 source=replay`: the committed v7 `.ouirec` at its recorded arrival times) from Ask + 0.15 s to 1.5 s after `stream_done`, at **1.8x** (the rate that fits the window; it is printed under the card) |
| 0:17.3-0:26.0 | "Same answer. Any world." beside the card: `Y` switches dungeon → paper → sci-fi; the keycap presses in sync. | `part=worlds`, 1x, from `y_paper` - 1.5 s |
| 0:26.0-0:33.0 | "Menus too.": `B` opens Brom's Stall, Buy (gold 120 → 60, Owned), `Y` to paper; B and Y keycaps. | `part=menus`, 1x, from `shop` - 0.6 s |
| 0:33.0-0:49.0 | "Drops into your game.": Starter Kit City Builder (Build, -$60), Godot TPS demo (Rapid Coil, 30 → 45), Godot Open RPG (Ruby Wand, coins 20 → 17), 5.2 s each, swiping sideways with motion blur. Labels name each game and say "recorded replay". | `record_integration_clips.sh` at 1920x1080 (city with `UI_SCALE=1.5`), 1x, from 0.8 / 0.9 / 0.9 s |
| 0:49.0-0:56.7 | "Every part is a Godot node.": the part inspector (minion → mage, Bake .tscn), then the baked scene in the Godot editor with a slow zoom towards the scene tree. | take from `model_swapped` - 1.6 s (4.3 s, 1x); editor capture 0.4-3.5 s |
| 0:56.7-0:59.0 | "Text in. World out." | composition |
| 0:59.0-1:03.3 | The d20 draws itself and fills, "OpenUI for Godot" with an underline, github.com/yigitcankzl/openui-godot, @openuidev. | composition |

### What is sped up, cut or hand-authored

- The scene build is shown at 1.8x (printed under the card); everything else is 1x.
- Each beat uses one window of its source; the build stops 1.5 s after the last statement; the inspector card runs from 1.6 s before the model swap through Bake.
- The menus are a hand-authored program (the game's PREVIEW chip is in frame).
- Text, pill, keycaps, labels and the d20 are drawn by the composition; nothing is drawn over the game footage.

### Motion

Timings follow the reference film, measured frame by frame at 10-30 fps: words resolve from an 18 px blur in 11 frames, 3 frames apart, and leave last word first; cards enter on a spring (damping 13) with a 14 px blur; beats meet in a 6-8 frame cross-blur; game cards swipe 38% sideways under a 60 px horizontal blur (an SVG filter) in about 0.3 s; the dot grid drifts and breathes slower than the cards (parallax). Remotion renders the frames offline in headless Chromium (`--muted`); nothing is played on the speakers.

### Sound

Music only. v10c: `tools/make_music_bed.py out.wav <seconds> game <sections> <accents> <whooshes>`, an upbeat game-trailer track generated with numpy/scipy (no samples, no downloads): 124 BPM, A minor (Am-F-C-G), four-on-the-floor kick, clap on 2 and 4, hats, a pumping bass, offbeat saw stabs, a square-wave lead hook and chip arps, kick sidechain ducking, a noise-IR reverb and a soft clipper. The cue list in `record_demo_v10.sh` follows the cuts: a riser into every beat, a 0.4 s hard stop right before "Drops into your game." (33.0 s) and before the logo (59.0 s), an impact on each, a stab and clap on every keycap press (19.2, 24.4, 27.0, 30.5 s) and a whoosh on every game swipe (38.7, 43.9, 53.6 s). The mix sets -14.5 LUFS with a limiter (measured -14.6 LUFS, peak -1.5 dBFS; X clip -14.8 LUFS). v10b used the calm `warm` mode (C major, 92 BPM) at -16 LUFS. A voice-over can be laid in later.

### X clip (12 s)

"A model answers in text." → the dungeon building at **3x** (label says 3×) → "Drops into your game." with the city builder from the streamed panel to Build and -$60 → the d20 logo.

## demo-v9 shot list

Chips are the game's own, at the game's normal size: "REPLAY of a live answer · qwen3-next-80b-instruct · first object 2.7 s" on the take (`demo_v9.gd` sets it from the recording; 2.7 s is the real latency of the v7 call), RECORDED REPLAY on the game panels, PREVIEW · hand-authored program on the menus. The only text added on top of game footage is a small "2×" badge and the Y / B / C keycaps.

| Time | Shot | Source |
|---|---|---|
| 0:00-0:04 | Title card: "Your AI answers in text.", then "What if it answered with a *game world*?" fades in. | `make_v9_cards.py` |
| 0:04-0:16 | The storyteller dialog (0.43 s at 1x), then the request typed, Ask, the wait and the whole stream into the dungeon at **2x** under the "2×" badge. | `demo_v9.gd part=main7 source=replay`: the committed v7 `.ouirec` (`examples/adventure/recordings/live/20261211T160850_free-skeleton-knights-guard-stone.ouirec`) at its recorded arrival times; take `typing`-0.43 s to `stream_done` |
| 0:16-0:22 | Triptych: the same answer in dungeon, pop-up book and holo-table, all three panels from the first frame. The game's 2D layers are hidden for these panels; a small note reads "REPLAY of a live answer · one program, three world themes". | `part=worlds clean=1 hold=7`; each panel is a crop of its own 1080p render (no upscaling: 800-864 px wide crops shown at 620 px) |
| 0:22-0:26 | Full frame: `Y` switches paper → sci-fi; the program strip does not change. Y keycap. | `part=worlds`, from `y_scifi` - 0.7 s |
| 0:26-0:32 | Starter Kit City Builder: the game alone, the City Advisor panel streams in, Build on Corner Homes, -$60 and the new building. | `record_integration_clips.sh` at 1920x1080, `UI_SCALE=1.5`, from 0.8 s |
| 0:32-0:38 | tps-demo: the Armory upgrade panel streams in, Rapid Coil is bought, the weapon stats go 30 → 45. | same, from 0.9 s |
| 0:38-0:44 | godot-open-rpg: Smith's Counter streams in, Ruby Wand (3 G) is bought, coins 20 → 17. | same, from 0.9 s |
| 0:44-0:52 | Menus: the shop window already on screen (B keycap), Buy (gold 120 → 60, button Owned), Y to paper, C opens the character sheet. | `part=menus` from `shop_done` + 0.05 s (the empty table before the shop is not shown) |
| 0:52-0:54 | Code card: `var view := OpenUIWorldView.new()`, `add_child(view)`, `view.push(chunk)`. | `make_v9_cards.py` |
| 0:54-0:56.7 | Inspector: model minion → mage (1.5 s), then Bake .tscn (1.2 s). The 0.5 s between the two is cut. | take `model_swapped` - 1.3 to + 0.2, `baked` - 0.9 to + 0.3 |
| 0:56.7-0:59 | The baked `part_inspector_dungeon.tscn` open in a real Godot editor at 1920x1080, `Enemy_foe_b` (Keep Skirmisher, now `Skeleton_Mage`) selected. | `editor` step, 2.6-4.9 s of the capture |
| 0:59-1:03 | End card: OpenUI for Godot, github.com/yigitcankzl/openui-godot, @openuidev. | `make_v9_cards.py` |

### What is sped up, cut or hand-authored

- The stream is shown at 2x (badge on screen the whole time); everything else is 1x.
- The integration clips start 0.8-0.9 s into each recording and run 6 s; a 1.2 s lead-in (`OPENUI_DEMO_LEAD`) keeps the game on its own before its panel opens. The panels are recorded replays (RECORDED REPLAY chip in frame); the clicks and their effects are real game code.
- The menus are a hand-authored program (PREVIEW chip in frame).
- Between the model swap and Bake, 0.5 s is cut. The editor needs about 75 s to load the scene; only 2.3 s of it is used.

### Sound

Game sound from the take, the worlds and the menus, under the generated music bed; the game clips and cards carry the bed only. Mixed to -16 LUFS. `demo-v9-novo.mp4` is the music-only cut; the `vo` step lays `s1_hook` … `s7_end` at 0.25, 4.3, 16.3, 26.3, 44.3, 52.3 and 59.3 s, speeds a line up to 1.12x if it is longer than its segment, and ducks the music under it.

### X clip (12 s)

Hook card (3 s) → triptych (3.5 s) → the city builder from the streamed panel to the click and -$60 (3.5 s) → end card (2 s). No captions; music bed from 0:16 of the generated track.

## demo-v8 shot list

One caption style throughout (Noto Sans Bold, white on a near-black box, bottom centre). Where a shot is cropped, the game's own mode chip is cut out of its corner and shown enlarged top right, so the source of every game shot stays readable: LIVE on the live take, REPLAY on replays, PREVIEW on the hand-authored Windows.

| Time | Shot | Source | Caption |
|---|---|---|---|
| 0:00-0:05.0 | Title cards: "Your AI answers in text." over a plain chat bubble, then "What if it answered with a game world?" (fade through black). | `make_v8_cards.py` | |
| 0:05.0-0:06.5 | The request typed into the storyteller dialog, pushed in on the dialog. **2x**, with a "2× speed" badge. | v7 live take 1.33-4.37 s | Ask for a scene |
| 0:06.5-0:10.7 | The pointer clicks Ask storyteller; the wait (0.9 s to the first chunk) and the first object at **1x**. Pushed in on the scroll and the table. The game's chip, enlarged top right, goes from "waiting for first object" to "first object 2.7 s" (the real latency). | take 4.37-8.57 s | Live model → OpenUI Lang → Godot nodes |
| 0:10.7-0:18.8 | The rest of the stream: the tower, the campfire, both knights, the die and the Say. **2x**, with the "2× speed" badge; the LIVE chip stays up. | take 8.57-24.67 s | same |
| 0:18.8-0:20.0 | The finished scene, full frame, 1x. | take 24.67-25.90 s | |
| 0:20.0-0:28.0 | Triptych: the same answer in dungeon, pop-up book and holo-table, panels coming in 0.35 s apart. The game's 2D layers (HUD, strip, chip) are hidden for these panels; the frame is labelled "REPLAY of the live answer". | `demo_v8.gd part=worlds clean=1 hold=8.5` (the take's `.ouirec` replayed) | One answer. Any style. (title) |
| 0:28.0-0:33.0 | Full frame: `Y` switches paper → sci-fi; the program strip on the left does not change. | `part=worlds` (HUD on, chip REPLAY) | `Y` next theme (key cap) |
| 0:33.0-0:36.0 | Code card: `var view := OpenUIWorldView.new()`, `add_child(view)`, `view.push(chunk)`. These are the real names (`addons/openui/world3d/openui_world_view.gd`); a real host also registers its anchors (README). | `make_v8_cards.py` | A few lines of GDScript |
| 0:36.0-0:38.2 | Part inspector on Keep Skirmisher: Health 4 → 1. Pushed in on the table and the inspector. | take 34.30-36.50 s | Edit any part |
| 0:38.2-0:40.7 | Model minion → mage, then Bake .tscn. 1.35 s between the two (take 36.50-37.85) is cut. | take 37.85-40.35 s | Edit any part · Bake it to a real scene file |
| 0:40.7-0:44.0 | The baked `part_inspector_dungeon.tscn` in the Godot 4.7 editor, pushed in on the scene tree and the viewport: `Enemy_foe_b` selected and framed. | `record_demo_v7.sh` editor step, re-shot for v8 (no burned-in caption) | Open it in the Godot editor |
| 0:44.0-0:54.0 | In-game Windows: `B` streams Brom's shop window; the pointer clicks Buy on the Fen Blade (purse 120 → 60, the button reads Owned, the blade on the counter reads SOLD); `Y` switches world and window to paper together; `C` streams the character sheet and quest log. Full frame, real time. | `demo_v8.gd part=menus`; chip PREVIEW · hand-authored program (`window-shop.oui`, `window-character.oui`) | Menus too. · They follow the theme · Shops, quest logs, character sheets |
| 0:54.0-1:00.0 | 2 s of each integration clip: Starter Kit City Builder (Build, -$60), TPS Demo (Rapid Coil, 30 → 45 rounds), Godot Open RPG (the smith's counter streaming in). Each clip's own RECORDED REPLAY chip is in frame. | `video/integrations/*.mp4` 4.2-6.2 / 4.0-6.0 / 1.2-3.2 s | Drops into your Godot game |
| 1:00.0-1:04.0 | End card: OpenUI for Godot, github.com/yigitcankzl/openui-godot, @openuidev, over a blurred frame of the sci-fi scene. | `make_v8_cards.py` | |

### What is sped up, cut or hand-authored

- Sped up, always under a "2× speed" badge: the typing (scripted input, not the model) and the stream after the first object. The stream at 2x is the paced live stream played twice as fast; nothing in it is re-ordered or dropped. The click, the wait and the first object play at 1x, so the first-object time on the chip is the real one.
- Cut: the take before the typing, 1.35 s of the inspector between the Health clicks and the model swap, and everything after the Bake (rolls and the take's own theme switches are not used). Each other shot is one continuous piece.
- Replays: the triptych and the `Y` moment replay the take's committed recording (`20261211T160850_free-skeleton-knights-guard-stone.ouirec`).
- Hand-authored: the shop and character windows (`examples/adventure/recordings/window-*.oui`); the chip says so.
- Cropped: the take shots are cropped and scaled up from 1280x720 (they were shot at 720p for v7); the v7 take's own captions are outside the crops. Every other game shot is rendered at 1920x1080.

### Sound

The music bed (`tools/make_music_bed.py`, 70 s) under the game's own sound; mixed to -16 LUFS integrated. `video/demo-v8-novo.mp4` is that mix. The `vo` step lays the voice-over over it: each line (from `level.sh`, -22 LUFS) starts at its segment (0.3, 5.3, 20.3, 33.3, 44.3, 54.2, 60.3 s), a line longer than its segment is sped up to fit (at most 12 %), the rest is ducked under the voice (sidechain), the mix goes to -16 LUFS, and the step prints the loudness of every segment. It needs only `demo-v8-novo.mp4`, so the voice can be dropped in later. The lines are in `video-v8-vo/vo.json` (outside the repo).

### X clip (12 s)

Title card "What if it answered with a game world?" (2 s) → the triptych (4 s) → Buy and `Y` in the shop window (4 s) → end card (2 s). Cut from the same segment files; same sound recipe.

# Demo video v7 (previous cut)

`video/demo-v7.mp4` (62.8 s, 1280x720, H.264 + AAC, no voice-over) and `video/x-clip-v7.mp4` (12 s) were the cut before v8, made by `tools/record_demo_v7.sh` and `tools/demo_v7.gd`. v7 opens on a 3-second hook: the finished scene in dungeon, paper and sci-fi under "One model answer. Three game worlds." Then comes a new live take that starts in dungeon (the adventure's default theme), with the Bake in dungeon and `Y` → paper → sci-fi at the end. The editor, Game view, panel path, end card and music bed are shot as in v6. `video/` is gitignored; the tools are the source of truth.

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

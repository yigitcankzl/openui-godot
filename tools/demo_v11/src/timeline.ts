// Demo video v11: the timeline, the source marks and the music cues. No imports, so the render
// step can also run it in Node (cues.ts) to cut the music to the same frames.

export const FPS = 30;
export const s2f = (s: number) => Math.round(s * FPS);

// Seconds in the source recordings, read from their logs by tools/record_demo_v11.sh.
export type Marks = {
	request: string;
	model: string;
	firstObject: number;
	ask: number; // take: Ask storyteller pressed
	done: number; // take: the stream finished
	swap: number; // take: model minion -> mage
	baked: number; // take: Bake .tscn done
	yPaper: number; // worlds: Y to the paper theme
	yScifi: number; // worlds: Y to the sci-fi theme
	shop: number; // menus: B opens the shop
	buy: number; // menus: Buy clicked
	yMenus: number; // menus: Y
	city: number; // integration clip start (s)
	tps: number;
	rpg: number;
	editor: number; // editor capture: first frame worth showing
	pgStream: number; // playground: Stream pressed
	pgY: number[]; // playground: the three Y presses
	pgScifi: number; // playground: sci-fi glass on
};

export const defaultMarks: Marks = {
	request: 'Two skeleton knights guard a stone bridge by a campfire and a ruined tower. Roll to strike.',
	model: 'qwen3-next-80b-instruct',
	firstObject: 2.7,
	ask: 5.267,
	done: 24.467,
	swap: 37.833,
	baked: 39.8,
	yPaper: 12.433,
	yScifi: 16.433,
	shop: 0.833,
	buy: 2.767,
	yMenus: 4.333,
	city: 0.6,
	tps: 1.0,
	rpg: 1.4,
	editor: 0.4,
	pgStream: 1.0,
	pgY: [4.6, 5.367, 6.133],
	pgScifi: 6.9,
};

// Seconds a theme switch takes to settle in the worlds footage (the cold open shows settled worlds).
export const SETTLE = 0.7; // the switch is an in-place reskin with a 0.42 s cross-fade

// ---------------------------------------------------------------- the film (frames)
export const T = {
	cold: [0, 150],
	pill: [146, 240],
	typeFrom: 158,
	typeTo: 218, // about 2 s of typing
	enter: 226,
	morph: [236, 256],
	build: [236, 520],
	worlds: [520, 790], // each world holds at least 1.5 s once settled
	menus: [790, 955],
	pg: [955, 1215],
	games: [1215, 1550], // three in-game builds, 3.5 s each at 1x
	nodes: [1550, 1780],
	outro: [1780, 1840],
	logo: [1840, 1970],
};
export const DEMO_FRAMES = 1970;

// the cold open: three settled worlds, cross-blurred
export const COLD = [0, 46, 96];

// the build plays from Ask to 1.5 s after the last statement, sped up to fit its window
export const buildRate = (M: Marks) => Math.round(((M.done + 1.5 - (M.ask + 0.15)) / ((T.build[1] - T.morph[0]) / FPS)) * 10) / 10;

// beats that play a recording: the card's first clip starts LEAD frames after the beat
export const LEAD = 14;
export const worldsFrom = (M: Marks) => M.yPaper - 1.6;
export const worldsKeys = (M: Marks) => [
	{at: T.worlds[0] + LEAD + s2f(1.6), key: 'Y'},
	{at: T.worlds[0] + LEAD + s2f(1.6 + M.yScifi - M.yPaper), key: 'Y'},
];
// the menus card opens once Brom's Stall has started to stream in (no empty table), just after B
export const menusFrom = (M: Marks) => M.shop + 0.45;
export const menusKeys = (M: Marks) => [
	{at: T.menus[0] + LEAD + 4, key: 'B'},
	{at: T.menus[0] + LEAD + s2f(M.yMenus - menusFrom(M)), key: 'Y'},
];
export const pgFrom = (M: Marks) => M.pgStream - 0.6;
export const pgKeys = (M: Marks) => M.pgY.map((y) => ({at: T.pg[0] + LEAD + s2f(y - pgFrom(M)), key: 'Y'}));
export const GAMES = {at: T.games[0] + LEAD, len: 105}; // three games, 3.5 s each
export const NODES = {at: T.nodes[0] + 10, len: 105}; // inspector 3.5 s, then the editor
// the editor shot zooms on the scene tree so its rows read at about 20 px in the film
export const EDITOR_ZOOM: [number, number] = [2.15, 2.3];
export const EDITOR_ORIGIN = '0% 19%'; // keeps the tree's top row (source y 110) in frame

// ---------------------------------------------------------------- the X clip (12 s)
export const X = {cold: [0, 66], coldCut: 30, build: [60, 196], games: [196, 312], logo: [312, 360]};
export const XCLIP_FRAMES = 360;

// ---------------------------------------------------------------- music cues (seconds)
const sec = (f: number) => Math.round((f / FPS) * 100) / 100;
export const cues = (M: Marks) => ({
	demoSeconds: sec(DEMO_FRAMES + 3),
	demoSections: [
		[0, 'groove'],
		[T.morph[0], 'groove'],
		[T.worlds[0], 'groove'],
		[T.menus[0], 'groove'],
		[T.pg[0], 'groove'],
		[T.games[0], 'peak'],
		[T.nodes[0], 'groove'],
		[T.outro[0], 'break'],
		[T.logo[0], 'logo'],
	]
		.map(([f, k]) => `${sec(f as number)}:${k}`)
		.join(','),
	demoAccents: [T.enter, ...worldsKeys(M), ...menusKeys(M), ...pgKeys(M)].map((k) => sec(typeof k === 'number' ? k : k.at)).join(','),
	demoWhooshes: [COLD[1], COLD[2], GAMES.at + GAMES.len, GAMES.at + 2 * GAMES.len, NODES.at + NODES.len].map(sec).join(','),
	xclipSeconds: sec(XCLIP_FRAMES + 3),
	xclipSections: [
		[0, 'groove'],
		[X.build[0], 'groove'],
		[X.games[0], 'peak'],
		[X.logo[0], 'logo'],
	]
		.map(([f, k]) => `${sec(f as number)}:${k}`)
		.join(','),
	xclipAccents: '',
	xclipWhooshes: String(sec(X.coldCut)),
});

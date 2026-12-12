// Demo video v11 (the v10 look, re-cut): the OpenUI for Godot story told in the grammar of a product film.
// Deep navy backdrop with a dot grid, one thing on screen at a time, words that resolve
// out of a blur, a typed request in a floating pill that grows into the game window, spring
// entrances, a slow camera push on every floating card and cross-blurs instead of cuts.
// All game footage is native 1920x1080 and only ever shown at or below 1:1.
import React from 'react';
import {
	AbsoluteFill,
	Easing,
	OffthreadVideo,
	Sequence,
	continueRender,
	delayRender,
	interpolate,
	spring,
	staticFile,
	useCurrentFrame,
	useVideoConfig,
} from 'remotion';
import {COLD, EDITOR_ORIGIN, EDITOR_ZOOM, FPS, GAMES, LEAD, Marks, NODES, SETTLE, T, X, buildRate, menusFrom, menusKeys, pgFrom, pgKeys, s2f, worldsFrom, worldsKeys} from './timeline';

const CLAMP = {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'} as const;
const OUT = Easing.bezier(0.16, 1, 0.3, 1);
const IN = Easing.bezier(0.5, 0, 0.75, 0);
const INOUT = Easing.bezier(0.45, 0, 0.25, 1);

// ---------------------------------------------------------------- palette
// The film's own identity: deep navy, a Godot-blue (#478cbf) glow, soft light text, a dot grid.
const dots = (c: string, r = 1.3) => `radial-gradient(circle at 50% 50%, ${c} ${r}px, transparent ${r + 0.6}px)`;
const TH = {
	bg: '#0b1422',
	glows: (t: number) => [
		`radial-gradient(48% 60% at ${10 + Math.sin(t / 6) * 5}% 108%, rgba(71,140,191,0.42), rgba(71,140,191,0) 72%)`,
		`radial-gradient(40% 50% at ${94 + Math.sin(t / 8) * 4}% -8%, rgba(120,110,210,0.22), rgba(120,110,210,0) 70%)`,
	],
	pattern: {image: dots('rgba(200,225,255,0.13)'), size: 40}, // the world texture under the camera
	ink: '#e9f0f8', // headline text
	muted: '#7d93ab',
	pill: '#132239', // pill and keycap face
	pillEdge: 'rgba(160,200,240,0.16)',
	accent: '#478cbf', // d20 body, pressed keycap
	accentFace: '#7fb4de',
	accentInk: '#e9f0f8',
	outline: 'rgba(160,200,240,0.22)', // card edge
	label: '#7d93ab', // mono labels under cards
	keyBase: '#2f5677', // the keycap's side
};
const SANS = 'Geist, sans-serif';
const MONO = '"Geist Mono", monospace';

// ---------------------------------------------------------------- fonts
const FONTS: [string, string, string][] = [
	['Geist', 'fonts/Geist-Regular.woff2', '400'],
	['Geist', 'fonts/Geist-Medium.woff2', '500'],
	['Geist', 'fonts/Geist-SemiBold.woff2', '600'],
	['Geist Mono', 'fonts/GeistMono-Regular.woff2', '400'],
	['Geist Mono', 'fonts/GeistMono-Medium.woff2', '500'],
];
let fontsLoading: Promise<void> | null = null;
const useFonts = () => {
	const [handle] = React.useState(() => delayRender('fonts'));
	React.useEffect(() => {
		fontsLoading =
			fontsLoading ??
			Promise.all(
				FONTS.map(([family, file, weight]) => {
					const face = new FontFace(family, `url(${staticFile(file)})`, {weight});
					return face.load().then((f) => {
						document.fonts.add(f);
					});
				}),
			).then(() => undefined);
		fontsLoading.then(() => continueRender(handle));
	}, [handle]);
};

// ---------------------------------------------------------------- motion helpers
// Blur-to-sharp in, sharp-to-blur out: the reference's only transition.
const blurInOut = (f: number, a: number, b: number, o: {inDur?: number; outDur?: number; blur?: number; rise?: number} = {}) => {
	const {inDur = 14, outDur = 10, blur = 16, rise = 12} = o;
	const pin = interpolate(f, [a, a + inDur], [0, 1], {...CLAMP, easing: OUT});
	const pout = interpolate(f, [b - outDur, b], [0, 1], {...CLAMP, easing: IN});
	return {
		opacity: Math.min(pin * 1.4, 1) * (1 - pout),
		filter: `blur(${(blur * (1 - pin) + blur * 0.9 * pout).toFixed(2)}px)`,
		transform: `translateY(${(rise * (1 - pin)).toFixed(2)}px) scale(${(1 + 0.025 * (1 - pin) - 0.02 * pout).toFixed(4)})`,
	};
};

const pop = (f: number, at: number, fps: number, damping = 12) =>
	spring({frame: f - at, fps, config: {damping, stiffness: 140, mass: 0.8}});

// ---------------------------------------------------------------- background
const Backdrop: React.FC = () => {
	const f = useCurrentFrame();
	const t = f / FPS;
	// the grid lives in the world: it drifts and breathes with the camera, slower than the cards
	const gs = 1 + 0.035 * Math.sin(t / 7);
	const gx = -t * 6;
	const gy = Math.sin(t / 5) * 10;
	return (
		<AbsoluteFill style={{background: TH.bg}}>
			<AbsoluteFill style={{background: TH.glows(t).join(',')}} />
			<AbsoluteFill
				style={{
					transform: `translate(${gx}px, ${gy}px) scale(${gs})`,
					backgroundImage: TH.pattern.image,
					backgroundSize: `${TH.pattern.size}px ${TH.pattern.size}px`,
					backgroundPosition: '-40px -60px',
					inset: -200,
				}}
			/>
		</AbsoluteFill>
	);
};

// ---------------------------------------------------------------- mascot: a d20, drawn by hand
const D20_PATHS = [
	'M50 4 L90 27 L90 73 L50 96 L10 73 L10 27 Z', // outline
	'M50 22 L76 66 L24 66 Z', // front face
	'M50 4 L50 22 M90 27 L50 22 M90 27 L76 66 M90 73 L76 66 M50 96 L76 66 M50 96 L24 66 M10 73 L24 66 M10 27 L24 66 M10 27 L50 22',
];
export const D20: React.FC<{size: number; draw?: number; fill?: number; style?: React.CSSProperties}> = ({size, draw = 1, fill = 1, style}) => (
	<svg width={size} height={size} viewBox="0 0 100 100" style={{overflow: 'visible', ...style}}>
		<path d={D20_PATHS[0]} fill={TH.accent} fillOpacity={fill} />
		<path d={D20_PATHS[1]} fill={TH.accentFace} fillOpacity={fill} />
		{D20_PATHS.map((d, i) => (
			<path
				key={i}
				d={d}
				fill="none"
				stroke={TH.accentInk}
				strokeWidth={i === 0 ? 5.5 : 4}
				strokeLinejoin="round"
				strokeLinecap="round"
				pathLength={1}
				strokeDasharray={1}
				strokeDashoffset={1 - draw}
			/>
		))}
		<text x="50" y="56" textAnchor="middle" fontFamily={SANS} fontWeight={600} fontSize="17" fill={TH.accentInk} opacity={fill}>
			20
		</text>
	</svg>
);

// ---------------------------------------------------------------- words that resolve one by one
const Words: React.FC<{
	lines: string[];
	start: number;
	end: number;
	size: number;
	mascot?: boolean;
	align?: 'left' | 'center';
	stagger?: number;
	style?: React.CSSProperties;
}> = ({lines, start, end, size, mascot, align = 'center', stagger = 5, style}) => {
	const f = useCurrentFrame();
	const {fps} = useVideoConfig();
	const words = lines.flatMap((l, li) => l.split(' ').map((w) => ({w, li})));
	const n = words.length;
	let k = 0;
	const m = pop(f, start - 2, fps, 11);
	const mout = interpolate(f, [end - 10, end], [0, 1], {...CLAMP, easing: IN});
	return (
		<div style={{display: 'flex', alignItems: 'flex-start', gap: size * 0.28, ...style}}>
			{mascot ? (
				<div
					style={{
						opacity: Math.min(1, m * 1.5) * (1 - mout),
						transform: `translateY(${size * 0.1}px) scale(${0.5 + 0.5 * m}) rotate(${(1 - m) * -18}deg)`,
						filter: `blur(${(mout * 12).toFixed(2)}px)`,
					}}
				>
					<D20 size={size * 0.86} />
				</div>
			) : null}
			<div style={{fontFamily: SANS, fontWeight: 500, fontSize: size, letterSpacing: '-0.035em', lineHeight: 1.08, color: TH.ink, textAlign: align}}>
				{lines.map((l, li) => (
					<div key={li} style={{whiteSpace: 'nowrap'}}>
						{l.split(' ').map((w, wi) => {
							const i = k++;
							const st = blurInOut(f, start + i * stagger, end - i * 2, {inDur: 11, outDur: 9, blur: 18, rise: 0});
							return (
								<span key={wi} style={{display: 'inline-block', marginRight: wi < l.split(' ').length - 1 ? '0.25em' : 0, ...st}}>
									{w}
								</span>
							);
						})}
					</div>
				))}
			</div>
		</div>
	);
};

// ---------------------------------------------------------------- the typed request
const wrap = (text: string, cols: number) => {
	const out: string[] = [];
	let line = '';
	for (const w of text.split(' ')) {
		if (line && (line + ' ' + w).length > cols) {
			out.push(line);
			line = w;
		} else line = line ? line + ' ' + w : w;
	}
	if (line) out.push(line);
	return out;
};

const PILL = {w: 1300, font: 40, padX: 44, padY: 30, lineH: 60};
const pillHeight = (lines: number) => PILL.padY * 2 + lines * PILL.lineH;

// the pill's layout for frame f: its height, the Enter press and the typed lines
const pillLayout = (text: string, f: number) => {
	const fps = FPS;
	const cols = Math.floor((PILL.w - PILL.padX * 2 - PILL.font * 1.2) / (PILL.font * 0.6));
	const full = wrap(text, cols);
	const typed = Math.round(interpolate(f, [T.typeFrom, T.typeTo], [0, text.length], CLAMP));
	// lay the typed characters out on the same lines as the full text
	const shown: string[] = [];
	let left = typed;
	full.forEach((l, i) => {
		const take = Math.max(0, Math.min(l.length + (i < full.length - 1 ? 1 : 0), left));
		left -= take;
		if (take > 0 || i === 0) shown.push(l.slice(0, take));
	});
	const typing = f >= T.typeFrom && f < T.typeTo + 4;
	const caretOn = typing || Math.floor(f / 16) % 2 === 0;
	// the pill grows a line at a time with a soft spring, like the reference's terminal
	let h = pillHeight(1);
	for (let i = 2; i <= full.length; i++) {
		const at = T.typeFrom + ((full.slice(0, i - 1).join(' ').length + 1) / text.length) * (T.typeTo - T.typeFrom);
		h += PILL.lineH * spring({frame: f - at, fps, config: {damping: 16, stiffness: 170}});
	}
	const press = f >= T.enter ? 1 - 0.015 * Math.sin(Math.min(1, (f - T.enter) / 8) * Math.PI) : 1;
	return {
		h,
		press,
		node: (
			<div style={{fontFamily: MONO, fontSize: PILL.font, lineHeight: `${PILL.lineH}px`, color: TH.ink, padding: `${PILL.padY}px ${PILL.padX}px`}}>
				{shown.map((l, i) => (
					<div key={i} style={{whiteSpace: 'pre'}}>
						<span style={{color: TH.muted}}>{i === 0 ? '› ' : '  '}</span>
						{l}
						{i === shown.length - 1 && caretOn ? (
							<span style={{display: 'inline-block', width: '0.6em', height: '1.05em', background: TH.ink, verticalAlign: '-0.17em'}} />
						) : null}
					</div>
				))}
			</div>
		),
	};
};

// ---------------------------------------------------------------- floating cards
// black depth shadows plus a soft Godot-blue rim so the cards lift off the dark backdrop
const SHADOW =
	'0 1px 2px rgba(0,0,0,0.15), 0 6px 16px rgba(0,0,0,0.2), 0 24px 60px rgba(0,0,0,0.3), 0 60px 120px rgba(0,0,0,0.2), 0 0 0 1px rgba(120,180,230,0.14), 0 0 90px rgba(71,140,191,0.26), 0 30px 140px rgba(71,140,191,0.14)';

type Clip = {src: string; from: number; dur: number; at: number; rate?: number; label?: string; zoom?: [number, number]; origin?: string; cross?: boolean};

// Horizontal motion blur for the swipes: CSS blur is round, an SVG filter can blur one axis.
const HBlur: React.FC<{id: string; x: number}> = ({id, x}) => (
	<svg width={0} height={0} style={{position: 'absolute'}}>
		<filter id={id} x="-20%" y="-5%" width="140%" height="110%">
			<feGaussianBlur stdDeviation={`${x.toFixed(2)} 0`} />
		</filter>
	</svg>
);

// One floating card that plays a list of clips back to back; clip changes swipe sideways with
// motion blur, like the reference's carousel of failure cards.
const Card: React.FC<{
	id: string;
	enter: number;
	exit: number;
	cx: number;
	cy: number;
	w: [number, number]; // width at enter and at exit (slow push-in)
	clips: Clip[];
	f: number;
}> = ({id, enter, exit, cx, cy, w, clips, f}) => {
	const {fps} = useVideoConfig();
	const sp = pop(f, enter, fps, 13);
	const out = interpolate(f, [exit - 10, exit], [0, 1], {...CLAMP, easing: IN});
	const width = interpolate(f, [enter, exit], w, {...CLAMP, easing: INOUT});
	const height = (width * 9) / 16;
	const blur = 14 * (1 - interpolate(f, [enter, enter + 13], [0, 1], {...CLAMP, easing: OUT})) + 14 * out;
	const drift = Math.sin((f - enter) / 70) * 6;
	return (
		<div
			style={{
				position: 'absolute',
				left: cx - width / 2,
				top: cy - height / 2 + drift,
				width,
				height,
				borderRadius: 18,
				overflow: 'hidden',
				background: '#111',
				boxShadow: SHADOW,
				outline: `1.5px solid ${TH.outline}`,
				opacity: Math.min(1, sp * 1.6) * (1 - out),
				transform: `translateY(${(1 - sp) * 46}px) scale(${0.9 + 0.1 * sp - 0.02 * out})`,
				filter: `blur(${blur.toFixed(2)}px)`,
			}}
		>
			{clips.map((c, i) => {
				const swipeIn = i === 0 ? 1 : interpolate(f, [c.at - 3, c.at + 9], [0, 1], {...CLAMP, easing: OUT});
				const next = clips[i + 1];
				const swipeOut = next ? interpolate(f, [next.at - 6, next.at + 3], [0, 1], {...CLAMP, easing: IN}) : 0;
				if (f < c.at - 3 || (next && f > next.at + 3)) return null;
				// cross: the next clip resolves in place over this one (a theme flip, not a new game)
				const crossIn = c.cross && i > 0;
				const crossOut = !!next?.cross;
				const x = (crossIn ? 0 : (1 - swipeIn) * 38) - (crossOut ? 0 : swipeOut * 38);
				const mb = (crossIn ? 0 : (1 - swipeIn) * 60) + (crossOut ? 0 : swipeOut * 60);
				const soft = (crossIn ? (1 - swipeIn) * 14 : 0) + (crossOut ? swipeOut * 8 : 0);
				const opacity = (crossIn ? swipeIn : Math.min(swipeIn * 2, 1)) * (crossOut ? 1 : 1 - swipeOut * 0.6);
				const z = c.zoom ? interpolate(f, [c.at, c.at + c.dur], c.zoom, {...CLAMP, easing: INOUT}) : 1;
				return (
					<div key={i} style={{position: 'absolute', inset: 0, transform: `translateX(${x}%)`, opacity, filter: mb > 0.3 ? `url(#${id}-mb${i})` : soft > 0.2 ? `blur(${soft.toFixed(2)}px)` : undefined}}>
						{mb > 0.3 ? <HBlur id={`${id}-mb${i}`} x={mb} /> : null}
						<div style={{position: 'absolute', inset: 0, transform: `scale(${z})`, transformOrigin: c.origin ?? '50% 50%'}}>
							<Sequence from={c.at - 3} durationInFrames={c.dur + 6} layout="none">
								<OffthreadVideo src={staticFile(c.src)} trimBefore={Math.max(0, s2f(c.from) - 3 * (c.rate ?? 1))} playbackRate={c.rate ?? 1} muted style={{width: '100%', height: '100%', objectFit: 'cover'}} />
							</Sequence>
						</div>
					</div>
				);
			})}
		</div>
	);
};

// A caption under a card naming the game it shows; swaps with a cross-blur.
const CardLabel: React.FC<{f: number; x: number; y: number; items: {at: number; until: number; text: string}[]}> = ({f, x, y, items}) => (
	<>
		{items.map((it, i) => (
			<div key={i} style={{position: 'absolute', left: x, top: y, fontFamily: MONO, fontSize: 21, color: TH.label, whiteSpace: 'nowrap', ...blurInOut(f, it.at, it.until, {blur: 10, rise: 6, inDur: 12, outDur: 8})}}>
				{it.text}
			</div>
		))}
	</>
);

// ---------------------------------------------------------------- keycap
const Keycap: React.FC<{f: number; x: number; y: number; enter: number; exit: number; presses: {at: number; key: string}[]}> = ({f, x, y, enter, exit, presses}) => {
	const {fps} = useVideoConfig();
	let key = presses[0]?.key ?? '';
	let last = -999;
	for (const p of presses) if (f >= p.at - 8) key = p.key;
	for (const p of presses) if (f >= p.at) last = p.at;
	const since = f - last;
	const down = since >= 0 && since < 30 ? Math.max(0, 1 - spring({frame: since - 5, fps, config: {damping: 10, stiffness: 200}})) : 0;
	const lit = since >= 0 && since < 26 ? interpolate(since, [0, 3, 18, 26], [0, 1, 1, 0], CLAMP) : 0;
	const swap = presses.find((p) => f >= p.at - 8 && f < p.at);
	const keyBlur = swap && presses.indexOf(swap) > 0 ? interpolate(f, [swap.at - 8, swap.at - 4], [8, 0], CLAMP) : 0;
	const size = 100;
	return (
		<div
			style={{
				position: 'absolute',
				left: x,
				top: y,
				width: size,
				height: size,
				borderRadius: 8,
				border: `3px solid ${TH.ink}`,
				background: `color-mix(in srgb, ${TH.accent} ${Math.round(lit * 100)}%, ${TH.pill})`,
				boxShadow: `0 ${6 - 5 * down}px 0 ${TH.keyBase}`,
				transform: `translateY(${5 * down}px)`,
				display: 'flex',
				alignItems: 'center',
				justifyContent: 'center',
				fontFamily: SANS,
				fontWeight: 500,
				fontSize: 56,
				color: TH.ink,
				...{opacity: blurInOut(f, enter, exit, {blur: 12}).opacity, filter: blurInOut(f, enter, exit, {blur: 12}).filter},
			}}
		>
			<span style={{filter: `blur(${keyBlur}px)`}}>{key}</span>
		</div>
	);
};

// ---------------------------------------------------------------- camera
// Every beat gets a slow push-in and a little lateral drift; beats meet under a cross-blur so
// the camera never visibly jumps.
const Camera: React.FC<{f: number; a: number; b: number; push?: number; dx?: number; dy?: number; children: React.ReactNode}> = ({f, a, b, push = 0.04, dx = -14, dy = -6, children}) => {
	const p = interpolate(f, [a, b], [0, 1], {...CLAMP, easing: Easing.bezier(0.33, 0, 0.67, 1)});
	return <AbsoluteFill style={{transform: `translate(${dx * p}px, ${dy * p}px) scale(${1 + push * p})`}}>{children}</AbsoluteFill>;
};

// ---------------------------------------------------------------- scenes
const Hook: React.FC<{f: number; a: number; b: number; lines: string[]; mascot?: boolean; size?: number}> = ({f, a, b, lines, mascot = true, size = 112}) =>
	f < a - 6 || f > b ? null : (
		<Camera f={f} a={a} b={b} push={0.035} dx={-8} dy={0}>
			<AbsoluteFill style={{alignItems: 'center', justifyContent: 'center'}}>
				<Words lines={lines} start={a - 2} end={b} size={size} mascot={mascot} stagger={3} />
			</AbsoluteFill>
		</Camera>
	);

const Opening: React.FC<{f: number; marks: Marks; rate: number; buildEnd: number}> = ({f, marks, rate, buildEnd}) => {
	if (f < T.pill[0] || f > buildEnd) return null;
	const pill = pillLayout(marks.request, f);
	const cardW0 = PILL.w;
	const m = interpolate(f, [T.morph[0], T.morph[1]], [0, 1], {...CLAMP, easing: OUT});
	const pIn = interpolate(f, [T.pill[0], T.pill[0] + 14], [0, 1], {...CLAMP, easing: OUT});
	// pill -> card: one box whose height springs from the pill to 16:9, then pushes in slowly
	const g = spring({frame: f - T.morph[0], fps: FPS, config: {damping: 15, stiffness: 95, mass: 1}});
	const push = interpolate(f, [T.morph[1], buildEnd], [0, 1], {...CLAMP, easing: INOUT});
	const width = interpolate(push, [0, 1], [cardW0, 1640]);
	const height = interpolate(g, [0, 1], [pill.h, (width * 9) / 16]);
	const out = interpolate(f, [buildEnd - 11, buildEnd], [0, 1], {...CLAMP, easing: IN});
	const textOut = interpolate(f, [T.morph[0] - 2, T.morph[0] + 7], [0, 1], {...CLAMP, easing: IN});
	const vidIn = interpolate(f, [T.morph[0] + 4, T.morph[0] + 18], [0, 1], {...CLAMP, easing: OUT});
	const cy = 540 + Math.sin((f - T.morph[0]) / 80) * 5 * m;
	const chip = `replay of a live answer · ${marks.model} · ${rate.toFixed(1).replace(/\.0$/, '')}×`;
	return (
		<AbsoluteFill>
			<div
				style={{
					position: 'absolute',
					left: 960 - width / 2,
					top: cy - height / 2 - (1 - pIn) * -14,
					width,
					height,
					borderRadius: interpolate(m, [0, 1], [10, 18]),
					background: m > 0.5 ? '#111' : TH.pill,
					boxShadow: SHADOW,
					outline: `1.5px solid ${m > 0.5 ? TH.outline : TH.pillEdge}`,
					overflow: 'hidden',
					opacity: Math.min(1, pIn * 1.5) * (1 - out),
					filter: `blur(${(14 * (1 - pIn) + 14 * out).toFixed(2)}px)`,
					transform: `scale(${pill.press * (1 + 0.02 * (1 - pIn))})`,
				}}
			>
				<div style={{position: 'absolute', inset: 0, background: TH.pill, opacity: 1 - vidIn}} />
				<div style={{position: 'absolute', left: 0, top: 0, width: PILL.w, opacity: 1 - textOut, filter: `blur(${(textOut * 12).toFixed(2)}px)`}}>{pill.node}</div>
				{f >= T.morph[0] ? (
					<div style={{position: 'absolute', inset: 0, opacity: vidIn, filter: `blur(${((1 - vidIn) * 16).toFixed(2)}px)`, transform: `scale(${1.04 - 0.04 * vidIn})`}}>
						<Sequence from={T.morph[0]} durationInFrames={buildEnd - T.morph[0] + 1} layout="none">
							<OffthreadVideo src={staticFile('take.mp4')} trimBefore={s2f(marks.ask + 0.15)} playbackRate={rate} muted style={{width: '100%', height: '100%', objectFit: 'cover'}} />
						</Sequence>
					</div>
				) : null}
			</div>
			{f < T.morph[0] + 8 ? (
				// whose words these are: the player types the request into the game
				<div style={{position: 'absolute', left: 960 - PILL.w / 2 + 4, top: cy - pill.h / 2 - 58, display: 'flex', alignItems: 'center', gap: 12, fontFamily: MONO, fontSize: 24, letterSpacing: '0.08em', color: TH.accentFace, ...blurInOut(f, T.pill[0] + 4, T.morph[0] + 6, {blur: 10, rise: 6})}}>
					<span style={{width: 12, height: 12, borderRadius: 6, background: TH.accentFace}} />
					PLAYER
				</div>
			) : null}
			{f >= T.morph[1] ? (
				<div style={{position: 'absolute', left: 960 - width / 2 + 6, top: cy + (width * 9) / 32 + 22, fontFamily: MONO, fontSize: 21, color: TH.label, whiteSpace: 'nowrap', ...blurInOut(f, T.morph[1] + 6, buildEnd, {blur: 10, rise: 6})}}>
					{chip}
				</div>
			) : null}
		</AbsoluteFill>
	);
};

// text on one side, a floating card on the other, a keycap under the text; `under` draws extra
// layers under the headline (the OpenUI Lang snippets), `tag` a small sticker on the card's corner
const Split: React.FC<{
	f: number;
	a: number;
	b: number;
	lines: string[];
	side: 'left' | 'right'; // where the text goes
	card: Omit<React.ComponentProps<typeof Card>, 'f' | 'cx' | 'cy'>;
	keys?: {at: number; key: string}[];
	labels?: {at: number; until: number; text: string}[];
	cardW?: number;
	textTop?: number;
	tag?: string;
	under?: (x: number) => React.ReactNode;
}> = ({f, a, b, lines, side, card, keys, labels, cardW = 1280, textTop = 400, tag, under}) => {
	if (f < a - 8 || f > b) return null;
	const textX = side === 'left' ? 96 : 70 + cardW + 76;
	const cardCx = side === 'left' ? 1920 - 70 - card.w[1] / 2 : 70 + card.w[1] / 2;
	const top = 540 - (card.w[1] * 9) / 32;
	return (
		<Camera f={f} a={a} b={b} push={0.02} dx={side === 'left' ? 10 : -10} dy={-4}>
			<div style={{position: 'absolute', left: textX, top: textTop}}>
				<Words lines={lines} start={a - 4} end={b} size={58} mascot align="left" stagger={3} />
			</div>
			{keys ? <Keycap f={f} x={textX + 58 * 0.86 + 58 * 0.28} y={textTop + 180} enter={a + 18} exit={b} presses={keys} /> : null}
			<Card {...card} f={f} cx={cardCx} cy={540} />
			{tag ? (
				<div style={{position: 'absolute', left: cardCx + card.w[1] / 2 - 24, top: top - 22, transform: 'translateX(-100%)', padding: '8px 18px', borderRadius: 999, background: TH.accent, color: TH.accentInk, fontFamily: MONO, fontWeight: 500, fontSize: 24, whiteSpace: 'nowrap', boxShadow: '0 8px 24px rgba(0,0,0,0.35)', ...blurInOut(f, card.enter + 16, b, {blur: 10, rise: 10})}}>
					{tag}
				</div>
			) : null}
			{under ? under(textX) : null}
			{labels ? <CardLabel f={f} x={cardCx - card.w[1] / 2 + 6} y={540 + (card.w[1] * 9) / 32 + 30} items={labels} /> : null}
		</Camera>
	);
};

// A floating card of OpenUI Lang: an excerpt of the program the game beside it streams.
const Snippet: React.FC<{f: number; x: number; y: number; at: number; until: number; file: string; lines: string[]}> = ({f, x, y, at, until, file, lines}) => {
	if (f < at - 2 || f > until) return null;
	return (
		<div style={{position: 'absolute', left: x, top: y, width: 640, borderRadius: 14, background: 'rgba(12,22,38,0.94)', boxShadow: SHADOW, outline: `1.5px solid ${TH.outline}`, padding: '18px 24px 20px', ...blurInOut(f, at, until, {blur: 12, rise: 10, inDur: 10, outDur: 7})}}>
			<div style={{fontFamily: MONO, fontSize: 19, color: TH.muted, marginBottom: 10}}>{file}</div>
			{lines.map((l, i) => {
				const m = l.match(/^(\s*)(\w+)( = )(\w+)?(.*)$/);
				return (
					<div key={i} style={{fontFamily: MONO, fontSize: 21, lineHeight: '32px', whiteSpace: 'pre', color: TH.ink}}>
						{m ? (
							<>
								{m[1]}
								<span style={{color: '#9cc7ea'}}>{m[2]}</span>
								<span style={{color: TH.muted}}>{m[3]}</span>
								<span style={{color: '#f0c674'}}>{m[4]}</span>
								{m[5]}
							</>
						) : (
							l
						)}
					</div>
				);
			})}
		</div>
	);
};

// excerpts of the three integrations' programs (examples/integrations/<game>/*.oui)
const SNIPPETS = [
	{file: 'city_advisor.oui · excerpt', lines: ['root = Col([head, planner, pickHouse, …])', 'pickHouse = Card([… Button("Build",', '  Action([@Run(buildHouse), @Run(city)]))])', 'city = Query("get_city_state", {}, …)', 'buildHouse = Mutation("build_structure", …)']},
	{file: 'upgrade_faster.oui · excerpt', lines: ['root = Col([head, ask, rapid, impact, …])', 'rapid = Card([Row([Title("RAPID COIL"),', '  Button("BUY  35 CR", Action(…))]), …])', 'weapon = Query("get_weapon", {}, …)', 'buyRapid = Mutation("buy_upgrade", …)']},
	{file: 'smith_shop.oui · excerpt', lines: ['root = Col([head, smith, ruby, azure, …])', 'smith = DialogueLine("Smith", "Forge is…")', 'ruby = Card([… Button("BUY", Action(…))])', 'inventory = Query("get_inventory", {}, …)', 'buyRuby = Mutation("buy_item", …)']},
];

const Logo: React.FC<{f: number; a: number; b: number}> = ({f, a, b}) => {
	if (f < a - 6) return null;
	const draw = interpolate(f, [a - 2, a + 22], [0, 1], {...CLAMP, easing: Easing.bezier(0.6, 0, 0.3, 1)});
	const fill = interpolate(f, [a + 20, a + 32], [0, 1], CLAMP);
	const line = interpolate(f, [a + 8, a + 36], [0, 1], {...CLAMP, easing: OUT});
	return (
		<Camera f={f} a={a} b={b + 40} push={0.03} dx={0} dy={-4}>
			<AbsoluteFill style={{alignItems: 'center', justifyContent: 'center'}}>
				<div style={{display: 'flex', flexDirection: 'column', alignItems: 'center', transform: 'translateY(-30px)'}}>
					<div style={{display: 'flex', alignItems: 'center', gap: 34, paddingBottom: 18, position: 'relative'}}>
						<D20 size={150} draw={draw} fill={fill} />
						<div style={{fontFamily: SANS, fontWeight: 600, fontSize: 132, letterSpacing: '-0.045em', color: TH.ink, lineHeight: 1}}>
							{['OpenUI', 'for', 'Godot'].map((w, i) => (
								<span key={w} style={{display: 'inline-block', marginRight: i < 2 ? '0.24em' : 0, ...blurInOut(f, a + 10 + i * 5, b + 999, {blur: 18, rise: 0})}}>
									{w}
								</span>
							))}
						</div>
						<div style={{position: 'absolute', left: -10, right: -10, bottom: 0, height: 4, borderRadius: 2, background: TH.ink, transform: `scaleX(${line})`, transformOrigin: 'left'}} />
					</div>
					<div style={{marginTop: 40, fontFamily: MONO, fontSize: 40, color: TH.muted, ...blurInOut(f, a + 28, b + 999, {blur: 12, rise: 8})}}>github.com/yigitcankzl/openui-godot</div>
					<div style={{marginTop: 22, fontFamily: MONO, fontSize: 27, color: TH.accentFace, ...blurInOut(f, a + 34, b + 999, {blur: 12, rise: 8})}}>71/71 conformance · 82/82 default library · 1 MB core addon</div>
					<div style={{marginTop: 14, fontFamily: MONO, fontSize: 26, color: TH.muted, ...blurInOut(f, a + 40, b + 999, {blur: 12, rise: 8})}}>@openuidev</div>
				</div>
			</AbsoluteFill>
		</Camera>
	);
};

// The cold open: the same answer in three settled worlds under the one-line pitch.
// shots: which worlds to show (0 dungeon, 1 paper, 2 sci-fi), one per cut
const ColdOpen: React.FC<{f: number; a: number; b: number; M: Marks; cuts: number[]; shots: number[]; w: [number, number]}> = ({f, a, b, M, cuts, shots, w}) => {
	if (f > b) return null;
	const froms = [M.yPaper - 1.6, M.yPaper + SETTLE, M.yScifi + SETTLE];
	const ends = [...cuts.slice(1), b];
	return (
		<Camera f={f} a={a} b={b} push={0.03} dx={0} dy={-4}>
			<div style={{position: 'absolute', left: 0, right: 0, top: 62, display: 'flex', justifyContent: 'center'}}>
				<Words lines={["OpenUI Lang → native Godot nodes"]} start={a - 10} end={b} size={78} stagger={2} />
			</div>
			<Card
				id="cold"
				f={f}
				enter={a - 14}
				exit={b}
				cx={960}
				cy={620}
				w={w}
				clips={cuts.map((at, i) => ({src: 'worlds.mp4', from: froms[shots[i]], dur: ends[i] - at, at: Math.max(at, a), cross: true}))}
			/>
		</Camera>
	);
};

// ---------------------------------------------------------------- the film
export const Demo: React.FC<{marks: Marks}> = ({marks}) => {
	useFonts();
	const f = useCurrentFrame();
	const M = marks;
	const G = GAMES.at;
	const GL = GAMES.len;
	const N0 = NODES.at;
	const NL = NODES.len;
	const rate = buildRate(M);
	return (
		<AbsoluteFill style={{background: TH.bg}}>
			<Backdrop />
			<ColdOpen f={f} a={T.cold[0]} b={T.cold[1]} M={M} cuts={COLD} shots={[0, 1, 2]} w={[1400, 1460]} />
			<Opening f={f} marks={M} rate={rate} buildEnd={T.build[1]} />
			<Split
				f={f}
				a={T.worlds[0]}
				b={T.worlds[1]}
				side="right"
				lines={['Same answer.', 'Any world.']}
				keys={worldsKeys(M)}
				card={{id: 'w', enter: T.worlds[0] + 10, exit: T.worlds[1], w: [1220, 1280], clips: [{src: 'worlds.mp4', from: worldsFrom(M) - 0.13, dur: T.worlds[1] - T.worlds[0], at: T.worlds[0] + LEAD}]}}
			/>
			<Split
				f={f}
				a={T.menus[0]}
				b={T.menus[1]}
				side="left"
				lines={['Menus too.']}
				keys={menusKeys(M)}
				card={{id: 'm', enter: T.menus[0] + 10, exit: T.menus[1], w: [1220, 1280], clips: [{src: 'menus.mp4', from: menusFrom(M) - 0.13, dur: T.menus[1] - T.menus[0], at: T.menus[0] + LEAD}]}}
			/>
			<Split
				f={f}
				a={T.pg[0]}
				b={T.pg[1]}
				side="right"
				lines={['Any OpenUI', 'answer.']}
				keys={pgKeys(M)}
				tag="82/82 default library"
				card={{id: 'p', enter: T.pg[0] + 10, exit: T.pg[1], w: [1220, 1280], clips: [{src: 'playground.mp4', from: pgFrom(M) - 0.13, dur: T.pg[1] - T.pg[0], at: T.pg[0] + LEAD}]}}
				labels={[{at: T.pg[0] + LEAD + 4, until: T.pg[1], text: 'Playground · upstream default-library sample · streamed, 1×'}]}
			/>
			<Split
				f={f}
				a={T.games[0]}
				b={T.games[1]}
				side="left"
				textTop={230}
				lines={['Drops into', 'your game.']}
				card={{
					id: 'g',
					enter: T.games[0] + 10,
					exit: T.games[1],
					w: [1220, 1280],
					clips: [
						{src: 'city.mp4', from: M.city, dur: GL, at: G, rate: GAMES.rate},
						{src: 'tps.mp4', from: M.tps, dur: GL, at: G + GL, rate: GAMES.rate},
						{src: 'rpg.mp4', from: M.rpg, dur: GL, at: G + 2 * GL, rate: GAMES.rate},
					],
				}}
				under={(x) =>
					SNIPPETS.map((s, i) => <Snippet key={i} f={f} x={x - 40} y={420} at={G + i * GL + 2} until={i < 2 ? G + (i + 1) * GL + 2 : T.games[1]} file={s.file} lines={s.lines} />)
				}
				labels={[
					{at: G + 4, until: G + GL + 2, text: `Starter Kit City Builder · recorded replay · ${GAMES.rate}×`},
					{at: G + GL + 4, until: G + 2 * GL + 2, text: `Godot TPS demo · recorded replay · ${GAMES.rate}×`},
					{at: G + 2 * GL + 4, until: T.games[1], text: `Godot Open RPG · recorded replay · ${GAMES.rate}×`},
				]}
			/>
			<Split
				f={f}
				a={T.nodes[0]}
				b={T.nodes[1]}
				side="right"
				lines={['Every part is', 'a Godot node.']}
				card={{
					id: 'n',
					enter: T.nodes[0] + 8,
					exit: T.nodes[1],
					w: [1220, 1280],
					clips: [
						{src: 'take.mp4', from: M.swap - 1.6, dur: NL, at: N0},
						{src: 'editor.mp4', from: M.editor, dur: T.nodes[1] - N0 - NL, at: N0 + NL, zoom: EDITOR_ZOOM, origin: EDITOR_ORIGIN},
					],
				}}
				labels={[
					{at: N0 + 4, until: N0 + NL + 2, text: 'edit a part · bake it to a .tscn'},
					{at: N0 + NL + 4, until: T.nodes[1], text: 'the baked scene in the Godot editor · scene tree'},
				]}
			/>
			<Hook f={f} a={T.outro[0]} b={T.outro[1]} lines={['Text in. World out.']} mascot={false} size={120} />
			<Logo f={f} a={T.logo[0]} b={T.logo[1]} />
		</AbsoluteFill>
	);
};

// 12 s cut for X: the pitch over the flip, the scene building at 3x, one game with its program, the name
export const XClip: React.FC<{marks: Marks}> = ({marks}) => {
	useFonts();
	const f = useCurrentFrame();
	const M = marks;
	const g0 = X.games[0] + 10;
	return (
		<AbsoluteFill style={{background: TH.bg}}>
			<Backdrop />
			<ColdOpen f={f} a={X.cold[0]} b={X.cold[1]} M={M} cuts={[0, X.coldCut]} shots={[0, 2]} w={[1400, 1440]} />
			<Card id="xb" f={f} enter={X.build[0]} exit={X.build[1]} cx={960} cy={540} w={[1300, 1560]} clips={[{src: 'take.mp4', from: M.ask + 0.15, dur: X.build[1] - X.build[0], at: X.build[0] + 2, rate: 3}]} />
			<CardLabel f={f} x={960 - 1560 / 2 + 6} y={540 + (1560 * 9) / 32 + 22} items={[{at: X.build[0] + 16, until: X.build[1], text: `replay of a live answer · ${M.model} · 3×`}]} />
			<Split
				f={f}
				a={X.games[0]}
				b={X.games[1]}
				side="left"
				textTop={230}
				lines={['Drops into', 'your game.']}
				card={{id: 'xg', enter: g0 - 2, exit: X.games[1], w: [1220, 1280], clips: [{src: 'city.mp4', from: M.city + 1.3, dur: X.games[1] - g0, at: g0}]}}
				under={(x) => <Snippet f={f} x={x - 40} y={420} at={g0 + 2} until={X.games[1]} file={SNIPPETS[0].file} lines={SNIPPETS[0].lines} />}
				labels={[{at: g0 + 4, until: X.games[1], text: 'Starter Kit City Builder · recorded replay'}]}
			/>
			<Logo f={f} a={X.logo[0]} b={X.logo[1]} />
		</AbsoluteFill>
	);
};

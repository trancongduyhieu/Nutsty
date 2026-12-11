import React from "react";
import { AbsoluteFill, Easing, Img, interpolate, Sequence, staticFile, useCurrentFrame } from "remotion";
import { Audio } from "@remotion/media";
import { LogoMark } from "./Logo";

// The cinematic cut (SHAPE.md): one dark silk world, single pieces of the real app rendered at 3-4x
// by harness/render_pieces.sh, a camera that keeps moving, short lines that stand alone.
// 30 fps on mixkit-441.mp3 (120 BPM: a beat is 15 frames, a bar 60).

type Lang = "vi" | "en";
const SANS = "InterDisplay";
const fontFace = `
@font-face { font-family: "${SANS}"; font-weight: 700; src: url(${staticFile("InterDisplay-Bold.ttf")}); }
@font-face { font-family: "${SANS}"; font-weight: 500; src: url(${staticFile("InterDisplay-Medium.ttf")}); }
`;
const HONEY = "#deb06c";
const INK = "#f4f1ea";
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const expoOut = Easing.bezier(0.16, 1, 0.3, 1);
const inOut = Easing.bezier(0.65, 0, 0.35, 1);
const lerp = (f: number, a: number, b: number, from: number, to: number, ease = inOut) =>
  interpolate(f, [a, b], [from, to], { ...clamp, easing: ease });

// ---- scenes, in frames ---------------------------------------------------------------------------
// The bed (public/music/bed-arct.wav, "Cinematic Intro" by arctsound from Pixabay with one boom
// cycle spliced in) lands a low boom every ~7.3 s. Each scene cuts on a boom; the tape is a half
// cycle; the close holds through the music's own breath and the logo lands on its final hit.
// Boom frames in the bed: 45, 267, 487, 710, 928, 1147, 1371; final hit 1628.
const BEAT = (60 / 129.2) * 30;
const BOOM = [45, 267, 487, 710, 928, 1147, 1371] as const;
const FINAL_HIT = 1628;
const CUT_AT = { home: 145, drop: BOOM[1], duet: BOOM[2], listen: BOOM[3], note: BOOM[4],
  tape: BOOM[5], search: BOOM[5] + 110, close: 1520 };
const CLOSE_HIT = FINAL_HIT - CUT_AT.close; // the logo lands on the music's final hit
const CLOSE_LEN = CLOSE_HIT + 100; // the hit rings out under the mark
const SCENES = [
  { id: "open", len: CUT_AT.home },
  { id: "home", len: CUT_AT.drop - CUT_AT.home },
  { id: "drop", len: CUT_AT.duet - CUT_AT.drop },
  { id: "duet", len: CUT_AT.listen - CUT_AT.duet },
  { id: "listen", len: CUT_AT.note - CUT_AT.listen },
  { id: "note", len: CUT_AT.tape - CUT_AT.note },
  { id: "tape", len: CUT_AT.search - CUT_AT.tape },
  { id: "search", len: CUT_AT.close - CUT_AT.search },
  { id: "close", len: CLOSE_LEN },
] as const;
const LEN: Record<string, number> = Object.fromEntries(SCENES.map((x) => [x.id, x.len]));
const START: Record<string, number> = {};
let acc = 0;
for (const s of SCENES) {
  START[s.id] = acc;
  acc += s.len;
}
export const cinematicFrames = acc;

const LINES: Record<string, Record<Lang, string>> = {
  home: { vi: "Nhà của mọi bài hát", en: "A home for every song" },
  drop: { vi: "Ném vào là nghe", en: "Drop it in, hear it" },
  duet: { vi: "Hát cùng nhau", en: "Sing it together" },
  listen: { vi: "Nghe cùng bạn", en: "Listen with friends" },
  note: { vi: "Để lại một ghi chú", en: "Leave a note" },
  tape: { vi: "Tặng một cuộn băng", en: "Gift a mixtape" },
  search: { vi: "Tìm ở mọi nguồn", en: "Search every source" },
  c1: { vi: "Nghe", en: "Listen" },
  c2: { vi: "Hát", en: "Sing" },
  c3: { vi: "Cùng nhau", en: "Together" },
  store: { vi: "Có trên Microsoft Store", en: "Available on the Microsoft Store" },
  platforms: { vi: "Linux  ·  Windows", en: "Linux  ·  Windows" },
};

// ---- the silk world ------------------------------------------------------------------------------
const Silk: React.FC = () => {
  const f = useCurrentFrame();
  const s = interpolate(f, [0, cinematicFrames], [1.06, 1.16]);
  const x = interpolate(f, [0, cinematicFrames], [30, -30]);
  // one slow light streak that crosses the cloth about every 8 seconds
  const streak = ((f / 240) % 1) * 160 - 30;
  return (
    <AbsoluteFill style={{ backgroundColor: "#030304", overflow: "hidden" }}>
      <Img
        src={staticFile("obsidian-silk.jpg")}
        style={{ width: "100%", height: "100%", objectFit: "cover", transform: `scale(${s}) translateX(${x}px)`, filter: "brightness(0.42) contrast(1.15) saturate(0.6)" }}
      />
      <AbsoluteFill
        style={{
          background: `linear-gradient(115deg, transparent ${streak - 14}%, rgba(255,236,206,0.07) ${streak}%, transparent ${streak + 14}%)`,
          mixBlendMode: "screen",
        }}
      />
      <AbsoluteFill style={{ background: "radial-gradient(75% 70% at 50% 50%, transparent 40%, rgba(0,0,0,0.78) 100%)" }} />
    </AbsoluteFill>
  );
};

// ---- a PNG sequence from the harness -------------------------------------------------------------
const Seq: React.FC<{ name: string; lang: Lang; from: number; frame: number; count: number; style?: React.CSSProperties }> = ({
  name, lang, from, frame, count, style,
}) => {
  const n = Math.max(0, Math.min(count - 1, Math.round(from + frame)));
  return <Img src={staticFile(`seq/${name}-${lang}/f${String(n).padStart(5, "0")}.png`)} style={{ display: "block", ...style }} />;
};

// a piece racks into focus from a soft blur, and racks out at the end of its scene
const focus = (f: number, len: number, inAt = 0, inLen = 18, outLen = 12) => {
  const a = lerp(f, inAt, inAt + inLen, 0, 1, expoOut);
  const b = lerp(f, len - outLen, len, 1, 0, Easing.in(Easing.cubic));
  const v = Math.min(a, b);
  return { opacity: v, filter: `blur(${((1 - v) * 18).toFixed(2)}px)` };
};

// a standalone line: alone on the silk for a beat and a half, then it gives the stage to the piece
const Line: React.FC<{ text: string; f: number; hold?: number; size?: number }> = ({ text, f, hold = 20, size = 76 }) => {
  const inV = lerp(f, 0, 14, 0, 1, expoOut);
  const outV = lerp(f, hold, hold + 12, 0, 1, Easing.in(Easing.cubic));
  if (outV >= 1) return null;
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
      <div
        style={{
          fontFamily: SANS, fontWeight: 700, fontSize: size, color: INK, letterSpacing: -1.5,
          opacity: inV * (1 - outV),
          filter: `blur(${((1 - inV) * 10 + outV * 16).toFixed(2)}px)`,
          transform: `translateY(${((1 - inV) * 18).toFixed(1)}px) scale(${(1 + outV * 0.08).toFixed(3)})`,
        }}
      >
        {text}
      </div>
    </AbsoluteFill>
  );
};

const Stage: React.FC<{ children: React.ReactNode; perspective?: number }> = ({ children, perspective = 1800 }) => (
  <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", perspective }}>{children}</AbsoluteFill>
);

// ---- 1. open: the mark draws itself on the silk --------------------------------------------------
const Open: React.FC = () => {
  const f = useCurrentFrame();
  const len = CUT_AT.home;
  const v = focus(f, len, 4, 20, 14);
  return (
    <Stage>
      <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 34, ...v, transform: `scale(${lerp(f, 0, len, 0.94, 1.04)})` }}>
        <LogoMark size={150} drawAt={BOOM[0] - 8} />
        <div style={{ fontFamily: SANS, fontWeight: 500, fontSize: 20, letterSpacing: 9, color: "rgba(244,241,234,0.7)", opacity: lerp(f, BOOM[0] + 18, BOOM[0] + 34, 0, 1) }}>
          NUTSTY
        </div>
      </div>
    </Stage>
  );
};

// ---- 1b. home: the whole app, the Home screen as it opens ---------------------------------------
// home sequence: 2552 x 1632 px (the 1276 x 816 pt window at 2x), shown at 1276 x 816
const Home: React.FC<{ lang: Lang; len: number }> = ({ lang, len }) => {
  const f = useCurrentFrame();
  const enter = 30;
  const t = f - enter;
  const v = focus(f, len, enter - 2, 22, 12);
  const settle = lerp(f, enter, enter + 48, 0, 1, expoOut);
  const drift = lerp(f, enter + 30, len, 0, 1, Easing.inOut(Easing.quad));
  const z = (0.84 + 0.16 * settle) * (1 + 0.1 * drift);
  return (
    <>
      <Line text={LINES.home[lang]} f={f} />
      <Stage perspective={2200}>
        <div
          style={{
            ...v,
            transform: `rotateX(${(1 - settle) * 16}deg) rotateY(${(1 - settle) * -12}deg) scale(${z}) translate(${drift * 90}px, ${drift * 70}px)`,
            borderRadius: 20, overflow: "hidden",
            boxShadow: "0 0 0 1px rgba(255,255,255,0.09), 0 70px 140px rgba(0,0,0,0.6)",
          }}
        >
          <Seq name="home" lang={lang} from={0} frame={Math.max(0, t)} count={165} style={{ width: 1276, height: 816 }} />
        </div>
      </Stage>
    </>
  );
};

// ---- 2. drop / 4. listen: the notch, the recurring character -------------------------------------
// notch sequence: 3096 x 1140 px (516 x 190 pt at 6x); peek 0.8 s, toast 3.0 s, faces 5.5 s, chat 7.6 s
const NOTCH_EDGE_MASK = "linear-gradient(90deg, transparent 0%, #000 16%, #000 84%, transparent 100%)";
const Notch: React.FC<{ lang: Lang; from: number; len: number; line: string; push: [number, number]; tilt: [number, number]; y: [number, number] }> = ({
  lang, from, len, line, push, tilt, y,
}) => {
  const f = useCurrentFrame();
  const enter = 34;
  const t = f - enter;
  const v = focus(f, len, enter - 2, 22, 12);
  const s = lerp(f, enter, len, push[0], push[1], Easing.out(Easing.quad));
  const r = lerp(f, enter, len, tilt[0], tilt[1], Easing.out(Easing.quad));
  const ty = lerp(f, enter, len, y[0], y[1], Easing.out(Easing.quad));
  return (
    <>
      <Line text={line} f={f} />
      <Stage>
        <div style={{ ...v, transform: `translateY(${ty}px) scale(${s}) rotateX(${r}deg)`, WebkitMaskImage: NOTCH_EDGE_MASK, maskImage: NOTCH_EDGE_MASK }}>
          <Seq name="notch" lang={lang} from={from} frame={Math.max(0, t)} count={360} style={{ width: 1548, height: 570 }} />
        </div>
      </Stage>
    </>
  );
};

// ---- 3. duet: the camera leans toward whoever sings -------------------------------------------------
// duet sequence: 2268 x 1410 px (756 x 470 pt at 3x), the crop starts at x 520, y 30 pt of the page.
// The singing line sits on the first row: a left singer's line starts near x 36 pt, a right
// singer's ends near x 716 pt; both voices together centre on x 378 pt.
const DUET = {
  seqFrom: 246, // 8.2 s into the demo song: left "Nói đi" 8.45-10.8, right "Anh nghe" 10.85-13.1, both 13.15-16.3
  rowY: 460, // y of the singing row in sequence pixels
  // [frame after the line leaves, focus x in sequence px, zoom, lean in degrees]: the focus walks
  // along the words as they are sung
  keys: [
    [0, 260, 1.95, 16],
    [76, 1150, 1.95, 13],
    [92, 1080, 1.95, -16],
    [146, 1800, 1.95, -13],
    [166, 1134, 1.25, 0],
    [225, 1134, 1.15, 0],
  ] as [number, number, number, number][],
};
const Duet: React.FC<{ lang: Lang; len: number }> = ({ lang, len }) => {
  const f = useCurrentFrame();
  const enter = 34;
  const t = f - enter;
  const k = DUET.keys;
  const at = (i: number) => interpolate(t, k.map((x) => x[0]), k.map((x) => x[i]), { ...clamp, easing: inOut });
  const fx = at(1);
  const zoom = at(2);
  const lean = at(3);
  // when zoomed in, the singing row sits a little above centre; zoomed out, the whole column centres
  const zoomedness = interpolate(zoom, [1.25, 1.95], [0, 1], clamp);
  const fy = interpolate(zoomedness, [0, 1], [640, DUET.rowY]);
  const v = focus(f, len, enter - 2, 22, 14);
  return (
    <>
      <Line text={LINES.duet[lang]} f={f} />
      <AbsoluteFill style={{ perspective: 1500, overflow: "hidden" }}>
        <div
          style={{
            position: "absolute", left: 960, top: interpolate(zoomedness, [0, 1], [540, 470]), width: 2268, height: 1410,
            transformOrigin: "0 0",
            transform: `rotateY(${lean}deg) scale(${zoom * 0.62}) translate(${-fx}px, ${-fy}px)`,
            ...v,
          }}
        >
          {/* the view's tab pills sit above the lyrics: keep them out of shot */}
          <Seq name="duet" lang={lang} from={DUET.seqFrom} frame={Math.max(0, t)} count={540} style={{ width: 2268, height: 1410, clipPath: "inset(190px 0 0 0)", WebkitMaskImage: "linear-gradient(180deg, transparent 190px, #000 300px)" }} />
        </div>
      </AbsoluteFill>
    </>
  );
};

// ---- 5. note: written right in the notch, a song picked from search, posted --------------------
// notenotch sequence: 3040 x 1920 px (760 x 480 pt at 4x), shown at 1520 x 960; the scene's second t
// is the harness's t + 0.4: typing 0.6-2.6, search opens 3.0, results 3.9, song picked 5.0, posted 6.2
const NOTE_KEYS: [number, number, number, number][] = [
  [0, 0, -440, 1.62], [1.67, 0, -440, 1.6], [2.37, 0, -400, 1.45], [2.97, 0, -260, 1.05], [4.07, 0, -260, 1.05],
  [4.57, 0, -440, 1.5], [5.17, 60, -440, 1.6], [5.67, 0, -400, 1.55], [6.27, 0, -390, 1.7],
];
const Note: React.FC<{ lang: Lang; len: number }> = ({ lang, len }) => {
  const f = useCurrentFrame();
  const enter = 34;
  const t = f - enter;
  const v = focus(f, len, enter - 2, 22, 12);
  const sec = Math.max(0, t) / 30;
  const k = NOTE_KEYS;
  const at = (i: number) => interpolate(sec, k.map((x) => x[0]), k.map((x) => x[i]), { ...clamp, easing: inOut });
  const fx = at(1), fy = at(2), z = at(3);
  const tilt = interpolate(sec, [0, 3.9, 5.0, 7.2], [12, 0, 0, 6], { ...clamp, easing: inOut });
  return (
    <>
      <Line text={LINES.note[lang]} f={f} />
      <Stage perspective={2000}>
        <div style={{ ...v, transform: `scale(${z}) translate(${-fx}px, ${-fy}px) rotateX(${tilt}deg)`, WebkitMaskImage: SEARCH_EDGE_MASK, maskImage: SEARCH_EDGE_MASK }}>
          <Seq name="notenotch" lang={lang} from={40} frame={Math.max(0, t)} count={240} style={{ width: 1520, height: 960 }} />
        </div>
      </Stage>
    </>
  );
};

// ---- 6. tape: the Blender cassette of the Mixtape room, reels turning, a title written on it -----
// Layers and positions come from the room itself (.impeccable/demo/mixtape/render, layout.js
// "desk"): cassette_0.png is 1112 x 712 px (2x); the tape packs sit behind the stadium window,
// clipped to it, the hubs turn on top, the title is handwritten in Bad Script with blue ballpoint.
const TAPE = { w: 1112, h: 712, hubs: [[334.5, 294], [725.5, 294]], hub: 194, pack: 402,
  window: { l: 226.4, t: 197.4, r: 278.4, b: 321.4, round: 96.6 }, label: { x: 120.6, y: 77.8, w: 828, h: 405, rot: 0.9 } };
const TAPE_TEXT: Record<Lang, [string, string]> = {
  vi: ["Phố Đêm, cho cậu", "tặng Hoài Vi  ·  12/2026"],
  en: ["City Lights, for you", "to Hoài Vi  ·  12/2026"],
};
const handFace = `@font-face { font-family: "BadScript"; src: url(${staticFile("tape/BadScript-Regular.ttf")}); }`;
const BlenderTape: React.FC<{ lang: Lang; t: number }> = ({ lang, t }) => {
  const progress = 0.3;
  const rMax = 2.05, rMin = 1.25;
  const rL = Math.sqrt(rMax * rMax - progress * (rMax * rMax - rMin * rMin));
  const rR = Math.sqrt(rMin * rMin + progress * (rMax * rMax - rMin * rMin));
  const sec = t / 30;
  const ang = [-(sec * 150) / (rL / rMax), -(sec * 150) / (rR / rMax)];
  const k = [rL / rMax, rR / rMax];
  const w = TAPE.window;
  const line = (start: number, len: number) => lerp(t, start, start + len, 0, 1, Easing.inOut(Easing.sin));
  const l1 = line(18, 34);
  const l2 = line(56, 26);
  const [title, sub] = TAPE_TEXT[lang];
  return (
    <div style={{ position: "relative", width: TAPE.w, height: TAPE.h }}>
      <style>{handFace}</style>
      <Img src={staticFile("tape/cassette_0.png")} style={{ position: "absolute", inset: 0, width: TAPE.w, height: TAPE.h }} />
      <div style={{ position: "absolute", inset: 0, clipPath: `inset(${w.t}px ${w.r}px ${w.b}px ${w.l}px round ${w.round}px)` }}>
        {TAPE.hubs.map(([x, y], i) => {
          const side = TAPE.pack * k[i];
          return (
            <div key={i} style={{ position: "absolute", left: x - side / 2, top: y - side / 2, width: side, height: side }}>
              <Img src={staticFile("tape/pack.png")} style={{ position: "absolute", inset: 0, width: side, height: side }} />
              <Img src={staticFile("tape/pack_grain.png")} style={{ position: "absolute", inset: 0, width: side, height: side, transform: `rotate(${ang[i]}deg)` }} />
            </div>
          );
        })}
        <div style={{ position: "absolute", inset: 0, background: "#1a1208", opacity: 0.12 }} />
      </div>
      {TAPE.hubs.map(([x, y], i) => (
        <Img key={i} src={staticFile("tape/hub.png")} style={{ position: "absolute", left: x - TAPE.hub / 2, top: y - TAPE.hub / 2, width: TAPE.hub, height: TAPE.hub, transform: `rotate(${ang[i]}deg)` }} />
      ))}
      <div style={{ position: "absolute", left: TAPE.label.x, top: TAPE.label.y, width: TAPE.label.w, height: TAPE.label.h, transform: `rotate(${TAPE.label.rot}deg)`, fontFamily: "BadScript", color: "#22306a" }}>
        <div style={{ position: "absolute", left: 102, top: 2, fontSize: 44, whiteSpace: "nowrap", clipPath: `inset(-20px ${(1 - l1) * 100}% -20px -10px)` }}>{title}</div>
        <div style={{ position: "absolute", left: 108, top: 72, fontSize: 26, whiteSpace: "nowrap", opacity: 0.9, clipPath: `inset(-20px ${(1 - l2) * 100}% -20px -10px)` }}>{sub}</div>
      </div>
    </div>
  );
};
const Tape: React.FC<{ lang: Lang; len: number }> = ({ lang, len }) => {
  const f = useCurrentFrame();
  const enter = 34;
  const t = (f - enter) * 1.45; // the tape gets half a boom cycle: its moves run 1.45x
  const v = focus(f, len, enter - 2, 22, 12);
  // close on the label while the title is written, glide to the right reel, settle on the whole tape
  const zoom = interpolate(t, [0, 56, 92, 116], [1.62, 1.55, 1.08, 1.04], { ...clamp, easing: inOut });
  const px = interpolate(t, [0, 50, 92], [-150, 60, 0], { ...clamp, easing: inOut });
  const py = interpolate(t, [0, 50, 92], [-150, -110, 0], { ...clamp, easing: inOut });
  const ry = interpolate(t, [0, 60, 100], [16, 6, 0], { ...clamp, easing: inOut });
  const rx = interpolate(t, [0, 100], [12, 3], { ...clamp, easing: inOut });
  return (
    <>
      <Line text={LINES.tape[lang]} f={f} />
      <Stage perspective={1600}>
        <div style={{ ...v, transform: `translate(${-px * zoom}px, ${-py * zoom}px) scale(${zoom}) rotateY(${ry}deg) rotateX(${rx}deg)`, filter: `${v.filter} drop-shadow(0 50px 60px rgba(0,0,0,0.6))` }}>
          <BlenderTape lang={lang} t={Math.max(0, t)} />
        </div>
      </Stage>
    </>
  );
};

// ---- 7. search: the source list, a query, one song picked straight from the results -----------
// search sequence: 3040 x 1920 px (760 x 480 pt at 4x), shown at 1520 x 960; source list open
// 1.3-3.4 s, typing from 3.8 s, results from 4.2 s, the first song picked at 6.4 s.
// [seconds into the sequence, focus x, focus y (css px from the sequence centre), zoom]
const SEARCH_KEYS: [number, number, number, number][] = [
  [0, -70, -420, 1.5],
  [1.2, -70, -400, 1.45],
  [1.8, -70, -290, 1.3],
  [3.4, -70, -290, 1.3],
  [4.0, -70, -430, 1.4],
  [4.9, 0, -40, 1.0],
  [5.9, 0, -40, 1.0],
  [6.5, -380, -230, 1.25],
  [7.2, -150, -330, 1.3],
  [8.0, 0, -420, 1.6],
];
const SEARCH_EDGE_MASK = "linear-gradient(90deg, transparent 0%, #000 4%, #000 96%, transparent 100%)";
const Search: React.FC<{ lang: Lang; len: number }> = ({ lang, len }) => {
  const f = useCurrentFrame();
  const enter = 34;
  const t = f - enter;
  const v = focus(f, len, enter - 2, 22, 12);
  const sec = Math.max(0, t) / 30;
  const k = SEARCH_KEYS;
  const at = (i: number) => interpolate(sec, k.map((x) => x[0]), k.map((x) => x[i]), { ...clamp, easing: inOut });
  const fx = at(1), fy = at(2), z = at(3);
  const tilt = interpolate(sec, [0, 4.9, 8], [10, 0, 6], { ...clamp, easing: inOut });
  return (
    <>
      <Line text={LINES.search[lang]} f={f} />
      <Stage perspective={2000}>
        <div style={{ ...v, transform: `scale(${z}) translate(${-fx}px, ${-fy}px) rotateX(${tilt}deg)`, WebkitMaskImage: SEARCH_EDGE_MASK, maskImage: SEARCH_EDGE_MASK }}>
          <Seq name="search" lang={lang} from={0} frame={Math.max(0, t)} count={255} style={{ width: 1520, height: 960 }} />
        </div>
      </Stage>
    </>
  );
};

// ---- 8. close: three words stack, then the mark and the store ----------------------------------------
const Close: React.FC<{ lang: Lang; len: number }> = ({ lang }) => {
  const f = useCurrentFrame();
  const words = [LINES.c1[lang], LINES.c2[lang], LINES.c3[lang]];
  // a word on each of the first three beats, then the music's own breath before its final hit
  const wordsOut = lerp(f, 3 * BEAT, 4.5 * BEAT, 0, 1, Easing.in(Easing.cubic)); // gone as the music holds its breath
  const mark = lerp(f, CLOSE_HIT, CLOSE_HIT + 18, 0, 1, expoOut);
  return (
    <>
      <Stage>
        <div style={{ display: "flex", flexDirection: "column", alignItems: "flex-start", opacity: 1 - wordsOut, filter: `blur(${wordsOut * 16}px)` }}>
          {words.map((w, i) => {
            const v = lerp(f, i * BEAT, i * BEAT + 14, 0, 1, expoOut);
            return (
              <div key={w} style={{ fontFamily: SANS, fontWeight: 700, fontSize: 104, lineHeight: 1.08, letterSpacing: -3, color: i === 2 ? HONEY : INK, opacity: v, filter: `blur(${(1 - v) * 12}px)`, transform: `translateY(${(1 - v) * 24}px)` }}>
                {w}
              </div>
            );
          })}
        </div>
      </Stage>
      {f >= CLOSE_HIT && (
        <Stage>
          <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 30, opacity: mark, filter: `blur(${(1 - mark) * 12}px)` }}>
            <LogoMark size={120} drawAt={CLOSE_HIT} />
            <div style={{ fontFamily: SANS, fontWeight: 700, fontSize: 56, color: INK, letterSpacing: -1.5 }}>Nutsty</div>
            <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 14, opacity: lerp(f, CLOSE_HIT + 20, CLOSE_HIT + 36, 0, 1) }}>
              <div style={{ fontFamily: SANS, fontWeight: 600, fontSize: 22, letterSpacing: 2, color: HONEY }}>{LINES.platforms[lang]}</div>
              <div style={{ fontFamily: SANS, fontWeight: 500, fontSize: 16, letterSpacing: 5, color: "rgba(244,241,234,0.62)", textTransform: "uppercase" }}>
                {LINES.store[lang]}
              </div>
            </div>
            <div style={{ fontFamily: SANS, fontWeight: 500, fontSize: 19, letterSpacing: 0.5, color: "rgba(244,241,234,0.78)", opacity: lerp(f, CLOSE_HIT + 34, CLOSE_HIT + 50, 0, 1) }}>
              github.com/trancongduyhieu/Nutsty
            </div>
          </div>
        </Stage>
      )}
    </>
  );
};

// ---- sound ---------------------------------------------------------------------------------------------
// The track carries the cuts (its booms) and the end (a held breath, then its final hit), so
// nothing is layered on the cuts; a little synth sub thickens the final hit under the logo.
const HIT = START.close + CLOSE_HIT;
const bedVolume = (f: number) => interpolate(f, [0, 3, cinematicFrames - 40, cinematicFrames], [0, 1, 1, 0], clamp) * BED_GAIN;
const BED_GAIN = 0.9;
// interface foley, timed to what the app pieces do on screen (scene start + frame in the scene).
// Quiet: the UI is heard, never louder than the bed.
type Hit = [scene: string, at: number, file: string, vol: number];
const typing = (scene: string, from: number, to: number, every: number, vol: number): Hit[] => {
  const out: Hit[] = [];
  for (let f = from, i = 0; f < to; f += every, i++) out.push([scene, Math.round(f + ((i * 7) % 3) - 1), `key-${(i % 4) + 1}`, vol * (0.8 + ((i * 5) % 4) * 0.08)]);
  return out;
};
const FOLEY: Hit[] = [
  ["home", 28, "open-1", 0.22],
  ["drop", 58, "drop-1", 0.3],          // the track peeks in
  ["drop", 124, "pop-1", 0.26],         // "Added to Up next"
  ["listen", 53, "pop-2", 0.22],        // a second friend joins
  ["listen", 92, "tick-1", 0.24],       // a chat line arrives
  ...typing("note", 34, 88, 5, 0.14),   // the note typed in
  ["note", 96, "click-soft-1", 0.3],    // the song chip
  ...typing("note", 108, 132, 5, 0.12), // the search query
  ["note", 156, "select-1", 0.3],       // a song picked
  ["note", 192, "key-enter-1", 0.26],   // posted
  ["note", 196, "confirm-1", 0.2],
  ["tape", 34, "drop-2", 0.18],         // the cassette lands
  ["search", 49, "open-1", 0.18],
  ["search", 73, "click-soft-2", 0.26], // the source list
  ["search", 136, "click-soft-3", 0.2],
  ...typing("search", 148, 168, 5, 0.12),
  ["search", 226, "select-2", 0.3],     // the song picked straight from the results
  ["close", 0, "tick-2", 0.2], ["close", Math.round(BEAT), "tick-2", 0.2], ["close", Math.round(2 * BEAT), "tick-1", 0.24],
];

export const Cinematic: React.FC<{ lang: Lang }> = ({ lang }) => {
  return (
    <AbsoluteFill style={{ backgroundColor: "#030304" }}>
      <style>{fontFace}</style>
      <Silk />
      <Sequence from={START.open} durationInFrames={LEN.open}><Open /></Sequence>
      <Sequence from={START.home} durationInFrames={LEN.home}><Home lang={lang} len={LEN.home} /></Sequence>
      <Sequence from={START.drop} durationInFrames={LEN.drop}>
        <Notch lang={lang} from={0} len={LEN.drop} line={LINES.drop[lang]} push={[2.0, 2.25]} tilt={[18, 6]} y={[400, 330]} />
      </Sequence>
      <Sequence from={START.duet} durationInFrames={LEN.duet}><Duet lang={lang} len={LEN.duet} /></Sequence>
      <Sequence from={START.listen} durationInFrames={LEN.listen}>
        <Notch lang={lang} from={170} len={LEN.listen} line={LINES.listen[lang]} push={[2.45, 2.15]} tilt={[-10, 0]} y={[440, 300]} />
      </Sequence>
      <Sequence from={START.note} durationInFrames={LEN.note}><Note lang={lang} len={LEN.note} /></Sequence>
      <Sequence from={START.tape} durationInFrames={LEN.tape}><Tape lang={lang} len={LEN.tape} /></Sequence>
      <Sequence from={START.search} durationInFrames={LEN.search}><Search lang={lang} len={LEN.search} /></Sequence>
      <Sequence from={START.close} durationInFrames={LEN.close}><Close lang={lang} len={LEN.close} /></Sequence>

      <Audio src={staticFile("music/bed-arct.wav")} volume={bedVolume} />
      {FOLEY.map(([scene, at, file, vol], i) => (
        <Sequence key={`f${i}`} from={START[scene] + at} durationInFrames={90}>
          <Audio src={staticFile(`sfx/${file}.wav`)} volume={vol} />
        </Sequence>
      ))}
      <Sequence from={HIT} durationInFrames={150}>
        <Audio src={staticFile("sfx/synth-hit.wav")} volume={0.3} />
      </Sequence>
    </AbsoluteFill>
  );
};

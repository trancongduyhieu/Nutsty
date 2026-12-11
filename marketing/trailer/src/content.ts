export type Lang = "vi" | "en";
type T = Record<Lang, string>;

// Single-gesture perceptual exponential camera (Apple / Raycast C1 continuous drift)
export type CamPose = { fx: number; fy: number; z: number; ax?: number; ay?: number };
export type CamGesture = {
  from: CamPose;
  to: CamPose;
  moveStart?: number;
  moveEnd: number;
  driftZ?: number;
  driftY?: number;
};

export type Spotlight = { x: number; y: number; w: number; h: number; from: number; to: number; r?: number };
export type Blur = { x: number; y: number; w: number; h: number; from?: number; to?: number; dy?: [number, number][] };
export type Cue = { f: number; sfx: string; vol?: number; duck?: boolean };
export type CutKind = "whip" | "fade" | "none";

export type BrandHookScene = {
  kind: "brandHook";
  id: string;
  frames: number;
  lead: T;
  accent: T;
};

export type ChapterCardScene = {
  kind: "chapterCard";
  id: string;
  frames: number;
  lead: T;
  accent: T;
  sfx: string;
};

export type AppScene = {
  kind: "app";
  id: string;
  clip: string | T;
  skip?: number;
  frames: number;
  cutIn?: CutKind;
  whipOut?: boolean;
  bassReactive?: boolean;
  cam: CamGesture;
  blurs?: Blur[];
  cues?: Cue[];
  musicGain?: number;
  spotlights?: Spotlight[];
};

export type LyricSuiteScene = {
  kind: "lyricSuite";
  id: string;
  frames: number;
  presets: { preset: number; start: number; end: number }[];
  cutIn?: CutKind;
  whipOut?: boolean;
  musicGain?: number;
};

export type Scene = BrandHookScene | ChapterCardScene | AppScene | LyricSuiteScene;

// ---- 59.4s Nutsty Overdrive Launch Film (1782 frames = 27.00 bars @ 109.09 BPM) -----------------
// Beat grid (Audio trimBefore=6): 1 beat = 16.5f, 2 beats = 33f, 4-beat bar = 66f.
// Exact bar boundaries:
//   0 Overdrive Hook -> 148 Duet (ends 330 = 5.0b) -> 330 Act 1 Lyrics (ends 561 = 8.5b)
//   -> 561 Act 2 Notch & Search (ends 990 = 15.0b) -> 990 Act 3 Listen & Note (ends 1254 = 19.0b)
//   -> 1254 Act 4 Cassette Mixtape (ends 1419 = 21.5b) -> 1419 Act 5 All Sources (ends 1617 = 24.5b)
//   -> 1617 Outro -> 1782 End (27.0 bars = 59.40s).
export const SCENES: Scene[] = [
  // 0..148 (4.93s): OVERDRIVE — Volumetric liquid-gold FFT wave + 3D macro letterform glide + Logo portal dive
  {
    kind: "brandHook",
    id: "brandHook",
    frames: 148,
    lead: { vi: "Trình phát nhạc cho desktop.", en: "The desktop music player." },
    accent: { vi: "Nghe chung.", en: "Together." },
  },

  // 148..330 (6.07s; 148+182 = 330 = 5.0 bars): Portal lands directly into 60fps real Nutsty syllable duet
  {
    kind: "app",
    id: "duet",
    clip: { vi: "clips/duet-vi.mp4", en: "clips/duet-en.mp4" },
    skip: 0.9,
    frames: 182,
    cutIn: "whip",
    whipOut: true,
    musicGain: 0.95,
    cam: {
      from: { fx: 0.64, fy: 0.34, z: 1.56, ax: 960, ay: 520 },
      to: { fx: 0.5, fy: 0.5, z: 0.92, ax: 960, ay: 540 },
      moveStart: 10,
      moveEnd: 108,
      driftZ: 0.975,
    },
  },

  // 330..380 (1.67s): Act 1 Chapter Card — Desktop Lyrics
  {
    kind: "chapterCard",
    id: "chapter1",
    frames: 50,
    lead: { vi: "Lời nổi", en: "Desktop lyrics," },
    accent: { vi: "ngay trên màn hình nền.", en: "floating over anything." },
    sfx: "click-soft-1",
  },

  // 380..561 (6.03s; 50+181 = 231 = 3.5 bars): Twilight desktop cycling 3 Nutsty lyric presets
  {
    kind: "lyricSuite",
    id: "desktopLyrics",
    frames: 181,
    cutIn: "whip",
    whipOut: true,
    musicGain: 0.96,
    presets: [
      { preset: 7, start: 0, end: 68 },
      { preset: 2, start: 58, end: 128 },
      { preset: 1, start: 118, end: 181 },
    ],
  },

  // 561..611 (1.67s): Act 2 Chapter Card — Notch Drop & Instant Search
  {
    kind: "chapterCard",
    id: "chapter2",
    frames: 50,
    lead: { vi: "Kéo thả vào đảo động.", en: "Drop into the notch." },
    accent: { vi: "Tìm & phát tức thì.", en: "Search & play instantly." },
    sfx: "click-soft-2",
  },

  // 611..726 (3.83s; 50+115 = 165 = 2.5 bars): Obsidian-Amber single song drag-and-drop to Notch
  {
    kind: "app",
    id: "dropSong",
    clip: "clips/dropsong.mp4",
    skip: 0.9,
    frames: 115,
    cutIn: "whip",
    whipOut: true,
    bassReactive: true,
    musicGain: 1.0,
    cam: {
      from: { fx: 0.44, fy: 0.24, z: 1.32, ax: 960, ay: 540 },
      to: { fx: 0.5, fy: 0.06, z: 2.24, ax: 960, ay: 420 },
      moveStart: 4,
      moveEnd: 44,
      driftZ: 1.04,
    },
    cues: [
      { f: 43, sfx: "drop-1", vol: 0.88, duck: true },
      { f: 50, sfx: "confirm-1", vol: 0.55 },
    ],
  },

  // 726..842 (3.87s): Obsidian-Amber full playlist drag-and-drop to Notch
  {
    kind: "app",
    id: "dropPlaylist",
    clip: "clips/dropplaylist.mp4",
    skip: 0.9,
    frames: 116,
    cutIn: "whip",
    whipOut: true,
    bassReactive: true,
    musicGain: 1.0,
    cam: {
      from: { fx: 0.41, fy: 0.18, z: 1.54, ax: 960, ay: 520 },
      to: { fx: 0.5, fy: 0.06, z: 2.28, ax: 960, ay: 420 },
      moveStart: 2,
      moveEnd: 38,
      driftZ: 1.04,
    },
    cues: [
      { f: 40, sfx: "drop-2", vol: 0.88, duck: true },
      { f: 47, sfx: "confirm-2", vol: 0.55 },
    ],
  },

  // 842..990 (4.93s; 116+148 = 264 = 4.0 bars): Click search icon -> search dropdown opens -> click track -> flying artwork to player bar!
  {
    kind: "app",
    id: "search",
    clip: "clips/search.mp4",
    skip: 0.35,
    frames: 148,
    cutIn: "whip",
    whipOut: true,
    bassReactive: true,
    musicGain: 1.0,
    cam: {
      // Starts focused tightly on the top notch search bar expansion & results, then glides smoothly out
      // right as the song is clicked so the flying album cover + bottom player bar playback are unmistakable!
      from: { fx: 0.47, fy: 0.17, z: 1.46, ax: 960, ay: 470 },
      to: { fx: 0.5, fy: 0.53, z: 0.95, ax: 960, ay: 540 },
      moveStart: 88,
      moveEnd: 130,
      driftZ: 1.025,
    },
    cues: [
      { f: 10, sfx: "click-soft-1", vol: 0.56 },
      { f: 96, sfx: "click-firm-1", vol: 0.62 },
      { f: 101, sfx: "whoosh-1", vol: 0.34 },
      { f: 114, sfx: "confirm-1", vol: 0.62, duck: true },
    ],
  },

  // 990..1040 (1.67s): Act 3 Chapter Card — Listen Together & 24h Song Notes
  {
    kind: "chapterCard",
    id: "chapter3",
    frames: 50,
    lead: { vi: "Nghe chung cùng bạn.", en: "Listen together." },
    accent: { vi: "Thả ghi chú 24 giờ.", en: "Drop a 24-hour note." },
    sfx: "click-soft-1",
  },

  // 1040..1139 (3.30s): Obsidian-Amber Listen Along droplet -> notch chat bubble
  {
    kind: "app",
    id: "listen",
    clip: "clips/listen.mp4",
    skip: 1.28,
    frames: 99,
    cutIn: "whip",
    whipOut: true,
    bassReactive: true,
    musicGain: 1.0,
    cam: {
      from: { fx: 0.5, fy: 0.09, z: 1.88, ax: 960, ay: 440 },
      to: { fx: 0.5, fy: 0.095, z: 2.18, ax: 960, ay: 430 },
      moveStart: 0,
      moveEnd: 28,
      driftZ: 1.04,
    },
    cues: [{ f: 18, sfx: "pop-1", vol: 0.86, duck: true }],
  },

  // 1139..1254 (3.83s; 50+99+115 = 264 = 4.0 bars): Obsidian-Amber 24h song note typing
  {
    kind: "app",
    id: "note",
    clip: { vi: "clips/note-vi.mp4", en: "clips/note-en.mp4" },
    skip: 2.6,
    frames: 115,
    cutIn: "whip",
    whipOut: true,
    bassReactive: true,
    musicGain: 1.0,
    cam: {
      from: { fx: 0.5, fy: 0.45, z: 1.56, ax: 960, ay: 540 },
      to: { fx: 0.5, fy: 0.45, z: 1.82, ax: 960, ay: 540 },
      moveStart: 0,
      moveEnd: 32,
      driftZ: 1.04,
    },
    cues: [
      { f: 9, sfx: "click-soft-2", vol: 0.52 },
      ...Array.from({ length: 14 }, (_, i) => ({ f: 25 + i * 4, sfx: `key-${(i % 4) + 1}`, vol: 0.24 })),
    ],
  },

  // 1254..1304 (1.67s): Dedicated Act 4 Chapter Card — Digital Cassette Mixtape Gift
  {
    kind: "chapterCard",
    id: "chapterMixtape",
    frames: 50,
    lead: { vi: "Ghi một cuốn băng cassette.", en: "Record a digital mixtape." },
    accent: { vi: "Gửi tặng bạn bè.", en: "Hand it to a friend." },
    sfx: "click-soft-2",
  },

  // 1304..1419 (3.83s; 50+115 = 165 = 2.5 bars): Cassette mixtape box with feathered privacy blurs
  {
    kind: "app",
    id: "mixFriend",
    clip: "clips/mixfriend.mp4",
    skip: 2.2,
    frames: 115,
    cutIn: "whip",
    whipOut: true,
    bassReactive: true,
    musicGain: 1.0,
    cam: {
      from: { fx: 0.54, fy: 0.46, z: 1.2, ax: 960, ay: 540 },
      to: { fx: 0.54, fy: 0.46, z: 1.4, ax: 960, ay: 540 },
      moveStart: 0,
      moveEnd: 36,
      driftZ: 1.04,
    },
    blurs: [
      { x: 0.558, y: 0.948, w: 0.134, h: 0.054, to: 26 },
      { x: 0.226, y: 0.296, w: 0.124, h: 0.062, from: 21, dy: [[21, 0.7], [24, 0.62], [30, 0.31], [36, 0.02], [42, 0]] },
      { x: 0.205, y: 0.63, w: 0.106, h: 0.045, from: 21, dy: [[21, 0.7], [24, 0.62], [30, 0.31], [36, 0.02], [42, 0]] },
    ],
    cues: [
      { f: 21, sfx: "click-firm-1", vol: 0.58 },
      { f: 25, sfx: "whoosh-2", vol: 0.3 },
    ],
  },

  // 1419..1469 (1.67s): Act 5 Chapter Card — Unified Music Sources
  {
    kind: "chapterCard",
    id: "chapter4",
    frames: 50,
    lead: { vi: "Spotify, YouTube Music & Tidal.", en: "Spotify, YouTube Music & Tidal." },
    accent: { vi: "Về một chỗ.", en: "All in one place." },
    sfx: "click-soft-1",
  },

  // 1469..1617 (4.93s; 50+148 = 198 = 3.0 bars): Honey-amber curtain wipe + 3 golden spotlights
  {
    kind: "app",
    id: "welcome",
    clip: { vi: "clips/welcome-vi.mp4", en: "clips/welcome-en.mp4" },
    skip: 4.9,
    frames: 148,
    cutIn: "whip",
    bassReactive: true,
    musicGain: 1.0,
    cam: {
      from: { fx: 0.5, fy: 0.5, z: 0.89, ax: 960, ay: 540 },
      to: { fx: 0.5, fy: 0.5, z: 0.96, ax: 960, ay: 540 },
      moveStart: 0,
      moveEnd: 46,
      driftZ: 1.028,
    },
    spotlights: [
      { x: 0.477, y: 0.2555, w: 0.474, h: 0.096, from: 50, to: 74, r: 16 },
      { x: 0.477, y: 0.3638, w: 0.474, h: 0.096, from: 76, to: 100, r: 16 },
      { x: 0.477, y: 0.4696, w: 0.474, h: 0.096, from: 102, to: 132, r: 16 },
    ],
    cues: [
      { f: 12, sfx: "click-soft-1", vol: 0.56 },
      { f: 19, sfx: "whoosh-1", vol: 0.34 },
    ],
  },
];

export const TEXT = {
  hookLead: { vi: "Nhạc mình. Gu mình.", en: "Your music. Your mood." },
  hookAccent: { vi: "Nghe chung.", en: "Together." },
  outro: { vi: "Có trên Microsoft Store", en: "Get it from the Microsoft Store" },
  outroPlatforms: { vi: "Windows & Linux", en: "Windows & Linux" },
  outroOpenSource: { vi: "Mã nguồn mở trên GitHub", en: "Open source on GitHub" },
  repoUrl: "github.com/trancongduyhieu/Nutsty",
};

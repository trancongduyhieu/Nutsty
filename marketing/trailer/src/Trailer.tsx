import React from "react";
import { AbsoluteFill, Easing, Img, interpolate, OffthreadVideo, Sequence, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { Audio, Video } from "@remotion/media";
import { TransitionSeries, linearTiming } from "@remotion/transitions";
import { fade } from "@remotion/transitions/fade";
import { bandsAt, bassAt } from "./audioEnvelope";
import {
  AppScene,
  Blur,
  BrandHookScene,
  CamGesture,
  ChapterCardScene,
  Cue,
  Lang,
  LyricSuiteScene,
  SCENES,
  Spotlight,
  TEXT,
} from "./content";
import { LogoMark } from "./Logo";

const SANS = "InterDisplay";
const SERIF_VI = "NotoSerifDisplay";
const SERIF_EN = "InstrumentSerif";

const fontFace = `
@font-face { font-family: "${SANS}"; font-weight: 700; src: url(${staticFile("InterDisplay-Bold.ttf")}); }
@font-face { font-family: "${SANS}"; font-weight: 500; src: url(${staticFile("InterDisplay-Medium.ttf")}); }
@font-face { font-family: "${SERIF_EN}"; font-weight: 400; font-style: normal; src: url(${staticFile("fonts/InstrumentSerif-Regular.ttf")}); }
@font-face { font-family: "${SERIF_EN}"; font-weight: 400; font-style: italic; src: url(${staticFile("fonts/InstrumentSerif-Italic.ttf")}); }
@font-face { font-family: "${SERIF_VI}"; font-weight: 400; font-style: normal; src: url(${staticFile("fonts/NotoSerifDisplay-Regular.ttf")}); }
@font-face { font-family: "${SERIF_VI}"; font-weight: 400; font-style: italic; src: url(${staticFile("fonts/NotoSerifDisplay-Italic.ttf")}); }
`;

const serifFor = (lang: Lang) => (lang === "vi" ? `"${SERIF_VI}", serif` : `"${SERIF_EN}", "${SERIF_VI}", serif`);

const expoOut = Easing.bezier(0.16, 1, 0.3, 1);
const dollyOut = Easing.bezier(0.22, 1, 0.36, 1);
const whipOutCurve = Easing.bezier(0.58, 0, 1, 0.42);
const smoothInOut = Easing.bezier(0.45, 0, 0.25, 1);
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const PURE_BLACK = "#030304";
const AMBER = "#deb06c";

// ---- timeline (30 fps, locked to mixkit-729.mp3: 109.09 BPM => 2 beats = 33f, 4-beat bar = 66f) -
const AUDIO_PHASE_OFFSET = 6; // aligns bar 1 precisely onto frame 0
const OUTRO = 165; // 5.5s = 2.5 bars
const FADE_T = 15;
const LENS = [...SCENES.map((s) => s.frames), OUTRO];
const TRANS: number[] = [
  ...SCENES.slice(1).map((s) => ("cutIn" in s && s.cutIn === "fade" ? FADE_T : 0)),
  0,
];
const STARTS: number[] = [0];
for (let i = 1; i < LENS.length; i++) {
  STARTS.push(STARTS[i - 1] + LENS[i - 1] - TRANS[i - 1]);
}
export const totalFrames = () => STARTS[STARTS.length - 1] + OUTRO;
const OUTRO_START = STARTS[STARTS.length - 1];

// ---- /impeccable zoom: Perceptual Exponential Camera + Continuous Drift (C1 continuity) ---------
const evalCamera = (cam: CamGesture, f: number, totalF: number) => {
  const s = cam.moveStart ?? 0;
  const e = Math.max(s + 1, cam.moveEnd);
  const t = interpolate(f, [s, e], [0, 1], { ...clamp, easing: expoOut });
  const lerp = (a: number, b: number) => a + (b - a) * t;
  const baseZ = Math.exp(Math.log(cam.from.z) + (Math.log(cam.to.z) - Math.log(cam.from.z)) * t);
  const driftProg = interpolate(f, [s, totalF], [0, 1], clamp);
  const driftMult = Math.pow(cam.driftZ ?? 1.03, driftProg);
  return {
    fx: lerp(cam.from.fx, cam.to.fx),
    fy: lerp(cam.from.fy, cam.to.fy) + (cam.driftY ?? 0) * driftProg,
    z: baseZ * driftMult,
    ax: lerp(cam.from.ax ?? 960, cam.to.ax ?? 960),
    ay: lerp(cam.from.ay ?? 540, cam.to.ay ?? 540),
  };
};

// Velocity-matched zoom-through wrapper: hands momentum cleanly across cuts with subtle shutter blur
const VelocityMatchStage: React.FC<{
  whipIn?: boolean;
  whipOut?: boolean;
  frames: number;
  children: React.ReactNode;
}> = ({ whipIn = false, whipOut = false, frames, children }) => {
  const f = useCurrentFrame();
  let scale = 1;
  let blur = 0;
  if (whipIn && f < 10) {
    const t = interpolate(f, [0, 10], [0, 1], { ...clamp, easing: expoOut });
    scale *= Math.exp(Math.log(0.925) * (1 - t));
    blur = Math.max(blur, (1 - t) * 3.6);
  }
  if (whipOut && f > frames - 7) {
    const t = interpolate(f, [frames - 7, frames], [0, 1], { ...clamp, easing: whipOutCurve });
    scale *= Math.exp(Math.log(1.075) * t);
    blur = Math.max(blur, t * 3.6);
  }
  return (
    <AbsoluteFill
      style={{
        transform: Math.abs(scale - 1) > 0.0005 ? `scale(${scale.toFixed(4)})` : undefined,
        filter: blur > 0.08 ? `blur(${blur.toFixed(2)}px)` : undefined,
      }}
    >
      {children}
    </AbsoluteFill>
  );
};

// ---- unified 4K Obsidian Dark Silk stage backdrop (continuous slow drift, zero edge seam) -------
const SilkBackdrop: React.FC<{ globalFrame: number; reactive?: boolean; brightness?: number }> = ({
  globalFrame,
  reactive = false,
  brightness = 0.5,
}) => {
  const total = totalFrames();
  const driftScale = Math.exp(interpolate(globalFrame, [0, total], [Math.log(1.045), Math.log(1.125)], clamp));
  const driftX = interpolate(globalFrame, [0, total], [26, -26], clamp);
  const bass = reactive ? bassAt(globalFrame + AUDIO_PHASE_OFFSET) : 0;
  return (
    <AbsoluteFill style={{ backgroundColor: PURE_BLACK }}>
      <Img
        src={staticFile("obsidian-silk.jpg")}
        style={{
          width: "100%",
          height: "100%",
          objectFit: "cover",
          transform: `scale(${driftScale.toFixed(4)}) translateX(${driftX.toFixed(1)}px)`,
          filter: `brightness(${(brightness + bass * 0.12).toFixed(3)}) contrast(1.13)`,
        }}
      />
    </AbsoluteFill>
  );
};

// ---- live 16-band audio-reactive micro-spectrum -------------------------------------------------
const LiveSpectrum: React.FC<{ globalFrame: number; opacity?: number; height?: number }> = ({
  globalFrame,
  opacity = 1,
  height = 24,
}) => {
  const bands = bandsAt(globalFrame + AUDIO_PHASE_OFFSET);
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 5, height, opacity }}>
      {bands.map((v, i) => {
        const idx = Math.abs(i - 7.5);
        const weight = 1 - (idx / 8.5) * 0.35;
        const barH = Math.max(3, Math.round((0.12 + v * 0.88 * weight) * height));
        const isWarm = i >= 5 && i <= 10;
        return (
          <div
            key={i}
            style={{
              width: 2.5,
              height: barH,
              borderRadius: 2,
              background: isWarm ? AMBER : "rgba(246,245,242,0.55)",
              opacity: 0.4 + v * 0.6,
            }}
          />
        );
      })}
    </div>
  );
};

// ---- OVERDRIVE 5s Brand Hook: 3D Macro Letterform Glide -> Logo Portal Zoom-Through ------------
const BRAND_LETTERS = ["N", "u", "t", "s", "t", "y"];

const BrandHookView: React.FC<{ scene: BrandHookScene; lang: Lang }> = ({ scene, lang }) => {
  const f = useCurrentFrame();
  const total = scene.frames; // 148f = 4.93s
  const bass = bassAt(f + AUDIO_PHASE_OFFSET);

  // Phase 1 (0..78): Immediate 3D macro dolly sweep across N-u-t-s-t-y with perspective tilt
  const letterIn = interpolate(f, [0, 12], [0, 1], { ...clamp, easing: expoOut });
  const glideT = interpolate(f, [0, 78], [0, 1], { ...clamp, easing: dollyOut });
  const pullZ = Math.exp(Math.log(3.1) * (1 - glideT)); // 3.10x -> 1.00x
  const panX = interpolate(glideT, [0, 1], [720, 0], clamp);
  const panY = interpolate(glideT, [0, 1], [48, 0], clamp);
  const rotY = interpolate(glideT, [0, 1], [-24, 0], clamp);
  const rotX = interpolate(glideT, [0, 1], [8, 0], clamp);

  // Kinetic chromatic edge shimmer strictly tied to dolly speed (vanishes cleanly when settled)
  const velocity = Math.max(0, 1 - glideT) * letterIn;

  // Living breathing settle (78..124)
  const settleZ = Math.exp(interpolate(f, [78, 124], [0, Math.log(1.05)], clamp));

  // Phase 3 (124..148): True Logo Portal Zoom-Through — locks onto LogoMark & flies straight into Duet!
  const diveT = interpolate(f, [124, total], [0, 1], { ...clamp, easing: whipOutCurve });
  const diveZ = Math.exp(Math.log(8.5) * diveT);
  const portalPanX = interpolate(diveT, [0, 1], [0, 315], clamp);
  const portalPanY = interpolate(diveT, [0, 1], [0, 42], clamp);
  const diveBlur = diveT * 9.0;
  const diveFade = interpolate(f, [total - 6, total], [1, 0], clamp);

  // Golden portal flare bursting from the center sound-bar of the LogoMark right as we cross the threshold
  const portalFlare = interpolate(f, [122, 138, total], [0, 0.72, 0.12], clamp);

  const stageScale = pullZ * settleZ * diveZ;
  const stageFadeIn = interpolate(f, [0, 10], [0, 1], { ...clamp, easing: expoOut });

  // Focal plane position gliding across the 6 letters (0 -> 5.8)
  const focalLetter = interpolate(f, [4, 66], [-0.5, 5.8], clamp);

  // Phase 2 (66..88): Positioning line reveal right under settled lockup
  const subReveal = interpolate(f, [66, 88], [0, 1], { ...clamp, easing: expoOut });

  // Sweeping amber keylight across obsidian silk
  const sheenX = interpolate(f, [0, 118], [14, 84], clamp);
  const sheenAlpha = interpolate(f, [0, 16, 108, 138], [0.04, 0.28 + bass * 0.1, 0.18, 0], clamp);

  return (
    <AbsoluteFill style={{ backgroundColor: PURE_BLACK }}>
      <AbsoluteFill style={{ opacity: stageFadeIn }}>
        <SilkBackdrop globalFrame={f} reactive brightness={0.44} />
        <AbsoluteFill
          style={{
            background: `radial-gradient(58% 52% at ${sheenX.toFixed(1)}% 48%, rgba(222,176,108,${sheenAlpha.toFixed(3)}) 0%, rgba(3,3,4,0) 70%)`,
          }}
        />
      </AbsoluteFill>

      {/* 3D Perspective Letterform & Logo Stage */}
      <AbsoluteFill
        style={{
          perspective: 1400,
          alignItems: "center",
          justifyContent: "center",
          opacity: letterIn * diveFade,
        }}
      >
        <div
          style={{
            display: "flex",
            flexDirection: "column",
            alignItems: "center",
            transform: `scale(${stageScale.toFixed(4)}) translate(${(panX + portalPanX).toFixed(1)}px, ${(panY + portalPanY).toFixed(1)}px) rotateY(${rotY.toFixed(2)}deg) rotateX(${rotX.toFixed(2)}deg)`,
            filter: diveBlur > 0.08 ? `blur(${diveBlur.toFixed(2)}px)` : undefined,
          }}
        >
          {/* Architectural Logo + Giant Letterform Wordmark */}
          <div style={{ display: "flex", alignItems: "center", gap: 38, position: "relative" }}>
            <div
              style={{
                position: "relative",
                opacity: interpolate(f, [44, 64], [0, 1], { ...clamp, easing: expoOut }),
                transform: `scale(${interpolate(f, [44, 68], [0.82, 1], { ...clamp, easing: expoOut }).toFixed(3)})`,
              }}
            >
              {/* Warm amber energy core glowing inside the LogoMark sound-bars before portal dive */}
              <div
                style={{
                  position: "absolute",
                  inset: -26,
                  borderRadius: "50%",
                  background: `radial-gradient(circle, rgba(255,222,168,${(0.14 + bass * 0.14 + portalFlare * 0.7).toFixed(3)}) 0%, rgba(222,176,108,0) 68%)`,
                  pointerEvents: "none",
                }}
              />
              <LogoMark size={150} drawAt={44} />
            </div>

            <div
              style={{
                display: "flex",
                alignItems: "baseline",
                fontFamily: SANS,
                fontSize: 204,
                fontWeight: 700,
                letterSpacing: "-0.04em",
                lineHeight: 0.96,
              }}
            >
              {BRAND_LETTERS.map((ch, idx) => {
                const dist = Math.abs(focalLetter - idx);
                const settleAll = interpolate(f, [60, 76], [0, 1], { ...clamp, easing: expoOut });
                const focus = Math.max(settleAll, Math.max(0, 1 - dist * 0.45));
                const letterBlur = (1 - focus) * 2.8;
                const letterY = (1 - focus) * 10;
                const letterAlpha = 0.45 + focus * 0.55;
                const chromaPx = (velocity * 3.4).toFixed(2);
                const chromaAlpha = (velocity * 0.55).toFixed(3);
                const coolAlpha = (velocity * 0.25).toFixed(3);
                return (
                  <span
                    key={idx}
                    style={{
                      display: "inline-block",
                      color: "#f6f5f2",
                      opacity: letterAlpha,
                      transform: `translateY(${letterY.toFixed(2)}px)`,
                      filter: letterBlur > 0.08 ? `blur(${letterBlur.toFixed(2)}px)` : undefined,
                      textShadow:
                        velocity > 0.04
                          ? `-${chromaPx}px 0 rgba(222,176,108,${chromaAlpha}), ${chromaPx}px 0 rgba(168,196,255,${coolAlpha}), 0 28px 72px rgba(0,0,0,0.72)`
                          : "0 28px 72px rgba(0,0,0,0.72)",
                    }}
                  >
                    {ch}
                  </span>
                );
              })}
            </div>
          </div>

          {/* Crisp positioning line — zero eyebrow, pure weight + serif italic contrast */}
          <div style={{ overflow: "hidden", marginTop: 28, paddingBottom: 6 }}>
            <div
              style={{
                display: "flex",
                alignItems: "baseline",
                gap: 12,
                opacity: subReveal * (1 - diveT),
                transform: `translateY(${((1 - subReveal) * 28).toFixed(1)}px)`,
              }}
            >
              <span
                style={{
                  fontFamily: SANS,
                  fontSize: 38,
                  fontWeight: 500,
                  letterSpacing: "-0.02em",
                  color: "rgba(246,245,242,0.9)",
                }}
              >
                {scene.lead[lang]}
              </span>
              <span
                style={{
                  fontFamily: serifFor(lang),
                  fontStyle: "italic",
                  fontSize: 48,
                  color: AMBER,
                }}
              >
                {scene.accent[lang]}
              </span>
            </div>
          </div>
        </div>
      </AbsoluteFill>

      {/* Subtle golden flash veil at the exact moment of crossing through the Logo portal */}
      {portalFlare > 0.02 && (
        <AbsoluteFill
          style={{
            pointerEvents: "none",
            background: `radial-gradient(45% 45% at 50% 50%, rgba(255,228,180,${(portalFlare * 0.42).toFixed(3)}) 0%, rgba(3,3,4,0) 75%)`,
          }}
        />
      )}
    </AbsoluteFill>
  );
};

// ---- Pure-Black Editorial Chapter Card (zero eyebrow, zero section numbers — pure craft) --------
const ChapterCardView: React.FC<{ scene: ChapterCardScene; lang: Lang }> = ({ scene, lang }) => {
  const f = useCurrentFrame();
  const n = scene.frames; // 50f = 1.67s
  const enter = interpolate(f, [0, 12], [0, 1], { ...clamp, easing: expoOut });
  const exitT = interpolate(f, [n - 7, n], [0, 1], { ...clamp, easing: whipOutCurve });
  const exitAlpha = 1 - exitT;
  const driftZ = Math.exp(interpolate(f, [0, n - 7], [Math.log(0.985), Math.log(1.032)], clamp));
  const exitZ = Math.exp(Math.log(1.14) * exitT);
  const scale = driftZ * exitZ;
  const blur = exitT * 4.5;

  return (
    <AbsoluteFill
      style={{
        backgroundColor: PURE_BLACK,
        alignItems: "center",
        justifyContent: "center",
      }}
    >
      <AbsoluteFill
        style={{
          background: "radial-gradient(46% 36% at 50% 50%, rgba(222,176,108,0.065) 0%, rgba(3,3,4,0) 72%)",
          opacity: enter * exitAlpha,
        }}
      />
      <div
        style={{
          maxWidth: 1480,
          padding: "0 72px",
          textAlign: "center",
          opacity: enter * exitAlpha,
          transform: `scale(${scale.toFixed(4)}) translateY(${((1 - enter) * 18).toFixed(1)}px)`,
          filter: blur > 0.08 ? `blur(${blur.toFixed(2)}px)` : undefined,
        }}
      >
        <span
          style={{
            fontFamily: SANS,
            fontSize: 56,
            fontWeight: 700,
            letterSpacing: "-0.025em",
            lineHeight: 1.24,
            color: "#f6f5f2",
          }}
        >
          {scene.lead[lang]}{" "}
        </span>
        <span
          style={{
            fontFamily: serifFor(lang),
            fontStyle: "italic",
            fontSize: 66,
            lineHeight: 1.2,
            color: AMBER,
          }}
        >
          {scene.accent[lang]}
        </span>
      </div>
    </AbsoluteFill>
  );
};

const WIN_W = 1500;
const WIN_H = (WIN_W * 1224) / 1914;

const SpotlightBox: React.FC<{ s: Spotlight }> = ({ s }) => {
  const f = useCurrentFrame();
  if (f < s.from || f > s.to) return null;
  const fadeIn = interpolate(f, [s.from, s.from + 5], [0, 1], { ...clamp, easing: expoOut });
  const fadeOut = interpolate(f, [s.to - 5, s.to], [1, 0], { ...clamp, easing: smoothInOut });
  const alpha = fadeIn * fadeOut;
  const sweep = interpolate(f, [s.from, s.to], [-35, 135], clamp);
  return (
    <div
      style={{
        position: "absolute",
        left: `${s.x * 100}%`,
        top: `${s.y * 100}%`,
        width: `${s.w * 100}%`,
        height: `${s.h * 100}%`,
        borderRadius: s.r ?? 14,
        opacity: alpha,
        pointerEvents: "none",
        overflow: "hidden",
        border: "1.5px solid rgba(222,176,108,0.68)",
        background: "linear-gradient(90deg, rgba(222,176,108,0.09) 0%, rgba(222,176,108,0.03) 100%)",
        boxShadow: "0 0 24px rgba(222,176,108,0.18), inset 0 1px 0 rgba(255,244,218,0.22)",
      }}
    >
      <div
        style={{
          position: "absolute",
          inset: 0,
          background: `linear-gradient(108deg, rgba(222,176,108,0) ${sweep - 24}%, rgba(255,232,188,0.18) ${sweep}%, rgba(222,176,108,0) ${sweep + 24}%)`,
        }}
      />
    </div>
  );
};

// Soft feathered privacy blur: blends seamlessly into cassette paper & dark suede without hard grey box edges
const BlurBox: React.FC<{ b: Blur }> = ({ b }) => {
  const f = useCurrentFrame();
  if ((b.from !== undefined && f < b.from) || (b.to !== undefined && f > b.to)) return null;
  const dy = b.dy ? interpolate(f, b.dy.map((d) => d[0]), b.dy.map((d) => d[1]), clamp) : 0;
  const feather = "radial-gradient(ellipse 84% 78% at 50% 50%, #000 54%, rgba(0,0,0,0.65) 74%, transparent 100%)";
  return (
    <div
      style={{
        position: "absolute",
        left: `${b.x * 100}%`,
        top: `${(b.y + dy) * 100}%`,
        width: `${b.w * 100}%`,
        height: `${b.h * 100}%`,
        borderRadius: 999,
        backdropFilter: "blur(10px)",
        WebkitBackdropFilter: "blur(10px)",
        background: "transparent",
        maskImage: feather,
        WebkitMaskImage: feather,
      }}
    />
  );
};

// Pure macro app showcase — zero caption text overlaid on the product UI
const AppSceneView: React.FC<{ scene: AppScene; lang: Lang; sceneStart: number }> = ({ scene, lang, sceneStart }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const g = sceneStart + f;
  const c = evalCamera(scene.cam, f, scene.frames);
  const bassPulse = scene.bassReactive ? 1 + bassAt(g + AUDIO_PHASE_OFFSET) * 0.007 : 1;
  const z = c.z * bassPulse;
  const w = WIN_W * z;
  const h = WIN_H * z;
  const clip = typeof scene.clip === "string" ? scene.clip : scene.clip[lang];

  return (
    <AbsoluteFill style={{ backgroundColor: PURE_BLACK }}>
      <SilkBackdrop globalFrame={g} reactive={scene.bassReactive} />
      <VelocityMatchStage whipIn={scene.cutIn === "whip"} whipOut={scene.whipOut} frames={scene.frames}>
        <div
          style={{
            position: "absolute",
            left: c.ax - c.fx * w,
            top: c.ay - c.fy * h,
            width: w,
            height: h,
            borderRadius: Math.round(18 * Math.min(c.z, 1.15)),
            overflow: "hidden",
            boxShadow: "0 46px 120px rgba(0,0,0,0.78), 0 12px 32px rgba(0,0,0,0.52), 0 0 0 1px rgba(255,255,255,0.14)",
          }}
        >
          <Video src={staticFile(clip)} muted trimBefore={Math.round((scene.skip ?? 0) * fps)} style={{ width: "100%", height: "100%", objectFit: "cover" }} />
          {(scene.spotlights ?? []).map((s, i) => (
            <SpotlightBox key={i} s={s} />
          ))}
          {(scene.blurs ?? []).map((b, i) => (
            <BlurBox key={i} b={b} />
          ))}
          <div
            style={{
              position: "absolute",
              inset: 0,
              borderRadius: "inherit",
              pointerEvents: "none",
              boxShadow: "inset 0 1px 0 rgba(255,255,255,0.22)",
            }}
          />
        </div>
      </VelocityMatchStage>
    </AbsoluteFill>
  );
};

// ---- uninterrupted twilight desktop wallpaper cycling 3 Nutsty lyric presets seamlessly ---------
const LYR_W = 2480;
const LYR_H = (LYR_W * 760) / 1600;

const MinimalDesktopBar: React.FC = () => (
  <div
    style={{
      position: "absolute",
      top: 0,
      left: 0,
      right: 0,
      height: 34,
      padding: "0 24px",
      display: "flex",
      alignItems: "center",
      justifyContent: "space-between",
      background: "rgba(8,10,16,0.44)",
      borderBottom: "1px solid rgba(255,255,255,0.08)",
      fontFamily: SANS,
      fontSize: 13,
      fontWeight: 500,
      color: "rgba(246,245,242,0.72)",
      letterSpacing: 0.2,
    }}
  >
    <span style={{ color: AMBER, fontWeight: 700 }}>Nutsty</span>
    <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
      <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round">
        <path d="M5 12.55a11 11 0 0 1 14.08 0" />
        <path d="M8.53 16.11a6 6 0 0 1 6.95 0" />
        <circle cx="12" cy="20" r="1" fill="currentColor" stroke="none" />
      </svg>
      <svg width="18" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round">
        <rect x="2" y="7" width="17" height="10" rx="2" />
        <path d="M22 11v2" />
        <rect x="4.5" y="9.5" width="10" height="5" rx="0.8" fill="currentColor" stroke="none" />
      </svg>
    </div>
  </div>
);

const LyricSuiteView: React.FC<{ scene: LyricSuiteScene; lang: Lang }> = ({ scene, lang }) => {
  const f = useCurrentFrame();
  const bgScale = Math.exp(interpolate(f, [0, scene.frames], [0, Math.log(1.055)], clamp));

  return (
    <AbsoluteFill style={{ backgroundColor: PURE_BLACK }}>
      <VelocityMatchStage whipIn={scene.cutIn === "whip"} whipOut={scene.whipOut} frames={scene.frames}>
        <Img
          src={staticFile("wallpaper.jpg")}
          style={{
            width: "100%",
            height: "100%",
            objectFit: "cover",
            transform: `scale(${bgScale.toFixed(4)})`,
            filter: "brightness(0.84) contrast(1.04)",
          }}
        />
        <AbsoluteFill
          style={{
            background: "linear-gradient(180deg, rgba(6,8,14,0.36) 0%, rgba(6,8,14,0.16) 44%, rgba(6,8,14,0.44) 100%)",
          }}
        />
        <MinimalDesktopBar />
        {scene.presets.map((p, idx) => {
          const isFirst = idx === 0;
          const isLast = idx === scene.presets.length - 1;
          const fadeIn = interpolate(f, [p.start, p.start + (isFirst ? 10 : 14)], [0, 1], { ...clamp, easing: expoOut });
          const fadeOut = isLast ? 1 : interpolate(f, [p.end - 12, p.end], [1, 0], { ...clamp, easing: smoothInOut });
          const alpha = fadeIn * fadeOut;
          return (
            <Sequence key={p.preset} from={p.start} durationInFrames={p.end - p.start}>
              <div style={{ position: "absolute", left: (1920 - LYR_W) / 2, top: 580 - LYR_H / 2, width: LYR_W, height: LYR_H, opacity: alpha }}>
                <OffthreadVideo src={staticFile(`lyrics/p${p.preset}-${lang}.webm`)} transparent muted style={{ width: "100%", height: "100%" }} />
              </div>
            </Sequence>
          );
        })}
      </VelocityMatchStage>
    </AbsoluteFill>
  );
};

// ---- Quiet Luxury Outro (Microsoft Store + Windows & Linux · GitHub + live spectrum) ------------
const WindowsIcon: React.FC = () => (
  <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
    <path d="M3 3h8.5v8.5H3V3zm9.5 0H21v8.5h-8.5V3zM3 12.5h8.5V21H3v-8.5zm9.5 0H21V21h-8.5v-8.5z" />
  </svg>
);

const LinuxIcon: React.FC = () => (
  <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
    <rect x="3" y="4" width="18" height="16" rx="3" />
    <path d="M7.5 10l3 2.5-3 2.5" />
    <path d="M12.5 15h4" />
  </svg>
);

const GitHubIcon: React.FC = () => (
  <svg width="19" height="19" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
    <path d="M12 2C6.48 2 2 6.58 2 12.23c0 4.52 2.87 8.35 6.84 9.7.5.1.68-.22.68-.49 0-.24-.01-.88-.01-1.73-2.78.62-3.37-1.37-3.37-1.37-.45-1.18-1.11-1.5-1.11-1.5-.91-.64.07-.62.07-.62 1 .07 1.53 1.05 1.53 1.05.9 1.57 2.35 1.12 2.92.86.09-.67.35-1.12.64-1.38-2.22-.26-4.56-1.14-4.56-5.07 0-1.12.39-2.03 1.03-2.75-.1-.26-.45-1.3.1-2.71 0 0 .84-.28 2.75 1.05A9.38 9.38 0 0 1 12 6.84c.85 0 1.71.12 2.51.35 1.91-1.33 2.75-1.05 2.75-1.05.55 1.41.2 2.45.1 2.71.64.72 1.03 1.63 1.03 2.75 0 3.94-2.34 4.81-4.57 5.06.36.32.68.94.68 1.9 0 1.37-.01 2.48-.01 2.82 0 .27.18.6.69.49A10.22 10.22 0 0 0 22 12.23C22 6.58 17.52 2 12 2z" />
  </svg>
);

const Outro: React.FC<{ lang: Lang; sceneStart: number }> = ({ lang, sceneStart }) => {
  const f = useCurrentFrame();
  const g = sceneStart + f;
  const word = interpolate(f, [14, 30], [0, 1], { ...clamp, easing: expoOut });
  const slogan = interpolate(f, [22, 38], [0, 1], { ...clamp, easing: expoOut });
  const store = interpolate(f, [32, 48], [0, 1], { ...clamp, easing: expoOut });
  const meta = interpolate(f, [42, 58], [0, 1], { ...clamp, easing: expoOut });

  return (
    <AbsoluteFill style={{ backgroundColor: PURE_BLACK, alignItems: "center", justifyContent: "center", fontFamily: SANS }}>
      <LogoMark size={136} drawAt={4} />
      <div style={{ overflow: "hidden", marginTop: 22, paddingBottom: 4 }}>
        <div
          style={{
            fontSize: 92,
            fontWeight: 700,
            color: "#f6f5f2",
            letterSpacing: -2.6,
            lineHeight: 1.04,
            opacity: word,
            transform: `translateY(${(1 - word) * 28}px)`,
          }}
        >
          Nutsty
        </div>
      </div>

      <div
        style={{
          marginTop: 10,
          display: "flex",
          alignItems: "baseline",
          gap: 10,
          opacity: slogan,
          transform: `translateY(${(1 - slogan) * 10}px)`,
        }}
      >
        <span style={{ fontSize: 32, fontWeight: 500, color: "rgba(246,245,242,0.78)", letterSpacing: -0.6 }}>{TEXT.hookLead[lang]}</span>
        <span style={{ fontFamily: serifFor(lang), fontStyle: "italic", fontSize: 39, color: AMBER }}>{TEXT.hookAccent[lang]}</span>
      </div>

      <div style={{ marginTop: 22 }}>
        <LiveSpectrum globalFrame={g} opacity={store * 0.85} height={22} />
      </div>

      <div
        style={{
          marginTop: 24,
          fontSize: 28,
          fontWeight: 500,
          color: "rgba(246,245,242,0.88)",
          opacity: store,
          transform: `translateY(${(1 - store) * 10}px)`,
        }}
      >
        {TEXT.outro[lang]}
      </div>

      <div
        style={{
          marginTop: 20,
          display: "flex",
          alignItems: "center",
          gap: 22,
          fontSize: 22,
          fontWeight: 500,
          color: "rgba(246,245,242,0.68)",
          opacity: meta,
          transform: `translateY(${(1 - meta) * 10}px)`,
        }}
      >
        <span style={{ display: "inline-flex", alignItems: "center", gap: 8 }}>
          <WindowsIcon />
          <LinuxIcon />
          <span>{TEXT.outroPlatforms[lang]}</span>
        </span>
        <span style={{ color: "rgba(246,245,242,0.28)" }}>·</span>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 8 }}>
          <GitHubIcon />
          <span>{TEXT.outroOpenSource[lang]}</span>
        </span>
      </div>

      <div
        style={{
          marginTop: 10,
          fontSize: 20,
          fontWeight: 500,
          letterSpacing: 0.3,
          color: AMBER,
          opacity: meta * 0.9,
          transform: `translateY(${(1 - meta) * 8}px)`,
        }}
      >
        {TEXT.repoUrl}
      </div>
    </AbsoluteFill>
  );
};

// ---- sound: deep dark minimal sub-bass (mixkit-729.mp3) + crisp tactile foley -------------------
type GCue = Cue & { g: number };
const cues = (): GCue[] => {
  const list: GCue[] = [];
  SCENES.forEach((s, i) => {
    if (s.kind === "brandHook") {
      // Overdrive acoustic ignition -> 3D letter sweep -> Logo portal surge -> Duet impact
      list.push({ g: STARTS[i] + 2, f: 0, sfx: "impact-soft-2", vol: 0.52 });
      list.push({ g: STARTS[i] + 16, f: 0, sfx: "whoosh-2", vol: 0.36 });
      list.push({ g: STARTS[i] + 124, f: 0, sfx: "whoosh-1", vol: 0.48 });
      list.push({ g: STARTS[i] + 145, f: 0, sfx: "impact-soft-2", vol: 0.62 });
    } else if (s.kind === "chapterCard") {
      list.push({ g: STARTS[i] + 2, f: 0, sfx: s.sfx, vol: 0.38 });
    } else if (s.kind === "app") {
      (s.cues ?? []).forEach((c) => list.push({ ...c, g: STARTS[i] + c.f }));
    }
  });
  list.push({ g: OUTRO_START + 4, f: 0, sfx: "impact-soft-2", vol: 0.65 });
  return list;
};

const MUSIC_GAIN = 0.38;

const musicVolume = (g: number) => {
  const total = totalFrames();
  let env = interpolate(g, [0, 14], [0, 0.96], clamp);
  SCENES.forEach((s, i) => {
    if (s.kind === "chapterCard") {
      const a = STARTS[i];
      if (g >= a && g < a + s.frames) env = 0.86;
    } else if ("musicGain" in s && s.musicGain !== undefined) {
      const a = STARTS[i];
      if (g >= a && g < a + s.frames) env = s.musicGain;
    }
  });
  // Luxury quiet settle over the final Outro
  if (g >= OUTRO_START - 12) {
    env = interpolate(g, [OUTRO_START - 12, OUTRO_START + 18, total - 78, total - 4], [1.0, 0.58, 0.46, 0.0], clamp);
  }
  let v = MUSIC_GAIN * env;
  for (const c of cues()) {
    if (c.duck) v *= interpolate(g, [c.g - 4, c.g, c.g + 10, c.g + 20], [1, 0.65, 0.65, 1], clamp);
  }
  return v;
};

const Sound: React.FC = () => (
  <>
    <Audio src={staticFile("music/mixkit-729.mp3")} trimBefore={AUDIO_PHASE_OFFSET} volume={(f) => musicVolume(f)} />
    {cues().map((c, i) => (
      <Sequence key={i} from={c.g} durationInFrames={22}>
        <Audio src={staticFile(`sfx/${c.sfx}.wav`)} volume={c.vol ?? 0.8} />
      </Sequence>
    ))}
  </>
);

// ---- assembly -----------------------------------------------------------------------------------
const fadeTiming = linearTiming({ durationInFrames: FADE_T, easing: smoothInOut });
const fadeCut = (key: string) => <TransitionSeries.Transition key={key} presentation={fade()} timing={fadeTiming} />;

export const Trailer: React.FC<{ lang: Lang }> = ({ lang }) => (
  <AbsoluteFill style={{ backgroundColor: PURE_BLACK }}>
    <style>{fontFace}</style>
    <TransitionSeries>
      {SCENES.flatMap((s, i) => {
        const items: React.ReactNode[] = [];
        if (i > 0 && "cutIn" in s && s.cutIn === "fade") items.push(fadeCut(`t${i}`));
        const sceneStart = STARTS[i];
        items.push(
          <TransitionSeries.Sequence key={s.id} name={s.id} durationInFrames={s.frames}>
            {s.kind === "brandHook" ? (
              <BrandHookView scene={s} lang={lang} />
            ) : s.kind === "chapterCard" ? (
              <ChapterCardView scene={s} lang={lang} />
            ) : s.kind === "app" ? (
              <AppSceneView scene={s} lang={lang} sceneStart={sceneStart} />
            ) : (
              <LyricSuiteView scene={s} lang={lang} />
            )}
          </TransitionSeries.Sequence>
        );
        return items;
      })}
      <TransitionSeries.Sequence name="Outro" durationInFrames={OUTRO}>
        <Outro lang={lang} sceneStart={OUTRO_START} />
      </TransitionSeries.Sequence>
    </TransitionSeries>
    <Sound />
  </AbsoluteFill>
);

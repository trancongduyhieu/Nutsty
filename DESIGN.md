---
name: Nutsty
description: Desktop music player whose glass window takes its colour from your wallpaper and the song playing.
colors:
  honey-amber: "#deb06c"
  honey-amber-hover: "#eed08c"
  ink-app: "#121212"
  ink-card: "#181818"
  ink-elevated: "#242424"
  ink-card-hover: "#282828"
  ink-highlight: "#2a2a2a"
  hairline: "#282828"
  divider: "#1f1f1f"
  velvet-backdrop: "#0a0b0e"
  text-primary: "#ffffff"
  text-secondary: "#b3b3b3"
  text-muted: "#727272"
  muted-rose: "#f43f5e"
  muted-rose-text: "#fda4af"
  muted-rose-text-hover: "#ffe4e6"
  chart-1: "#3987E5"
  chart-2: "#D95926"
  chart-3: "#199E70"
  chart-4: "#C98500"
  chart-5: "#D55181"
  chart-other: "#5A5A5A"
typography:
  display:
    fontFamily: "Instrument Serif, Noto Serif, serif"
    fontSize: "34px"
    fontWeight: 400
    lineHeight: 1.1
  headline:
    fontFamily: "Inter, SF Pro Display, sans-serif"
    fontSize: "28px"
    fontWeight: 900
    lineHeight: 1.15
  title:
    fontFamily: "Inter, SF Pro Display, sans-serif"
    fontSize: "15px"
    fontWeight: 700
    lineHeight: 1.3
  body:
    fontFamily: "Inter, SF Pro Display, sans-serif"
    fontSize: "13px"
    fontWeight: 500
    lineHeight: 1.4
  label:
    fontFamily: "Inter, SF Pro Display, sans-serif"
    fontSize: "11px"
    fontWeight: 600
    lineHeight: 1.3
    letterSpacing: "0.5px"
rounded:
  badge: "4px"
  button: "8px"
  card: "12px"
  pill: "16px"
  stat-card: "22px"
  setting-card: "20px"
  setting-sub: "12px"
  panel: "24px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "16px"
  lg: "24px"
components:
  button-accent:
    backgroundColor: "{colors.honey-amber}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.button}"
    padding: "8px 16px"
    typography: "{typography.label}"
  button-destructive:
    backgroundColor: "{colors.muted-rose}"
    textColor: "{colors.muted-rose-text}"
    rounded: "{rounded.button}"
    padding: "8px 16px"
  card-track:
    backgroundColor: "{colors.ink-card}"
    rounded: "{rounded.card}"
    padding: "8px"
  card-track-hover:
    backgroundColor: "{colors.ink-card-hover}"
  chip-mood:
    backgroundColor: "{colors.honey-amber}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.pill}"
    padding: "6px 14px"
  nav-arrow:
    backgroundColor: "{colors.honey-amber}"
    size: "32px"
  card-stat:
    rounded: "{rounded.stat-card}"
    padding: "18px 22px"
  card-setting:
    rounded: "{rounded.setting-card}"
    padding: "18px 20px"
  card-setting-sub:
    rounded: "{rounded.setting-sub}"
    padding: "8px 12px"
  value-display:
    typography: "{typography.headline}"
    textColor: "{colors.text-primary}"
  window:
    backgroundColor: "{colors.ink-app}"
    rounded: "{rounded.panel}"
---

# Design System: Nutsty

<!-- impeccable:design-map -->
Name: Nutsty
Colors: primary: honey-amber #deb06c; neutral: ink-app #121212; danger: muted-rose #f43f5e; data: chart-categorical #3987E5; neutral: velvet-backdrop #0a0b0e; data: mark derived
Fonts: Instrument Serif (display); Inter (headline, title, body, label)
Spacing: xs 4px, sm 8px, md 16px, lg 24px
Radius: badge 4px, button 8px, card 12px, pill 16px, stat-card 22px, setting-card 20px, setting-sub 12px, panel 24px
North Star: "The Glass on Your Wallpaper"
Rules:
- The Borrowed Colour Rule. Interactive colour always comes from `accentColor` (or `effectiveAccentColor`).
- The No Dead Grey Rule. Buttons, pills, selectors and popovers never use flat greys such as white at 6 or 8%, `#18181b` or `#27272a`.
- The Pause Shows the Wallpaper Rule. Backdrop opacity is tied to `win.currentTrack && win.isPlaying`, never to `currentTrack` alone, otherwise pausing locks the window to opaque black.
- The Diacritic Fallback Rule. Any serif display text must switch to Noto Serif when the string contains Vietnamese diacritics, as `EnchantingSentence.qml` does.
- The Never Fake Glass Rule. Never replace Liquid Glass with a plain `Rectangle` of milky white at 10%.
- The Lite Mode Rule. Every whole-window or per-frame effect must have a Lite mode path that keeps it static or switches it off.
- The Anti-Capsule Rule. Never use `radius = height / 2` on buttons, cards or badges.
Don't:
- Don't use emoji anywhere in the interface.
- Don't use dead grey buttons or popovers (white at 6 or 8%, `#18181b`, `#27272a`).
- Don't make capsules (`radius = height / 2`) except for mood chips.
- Don't nest boxes inside boxes.
- Don't build settings as iOS grouped lists of thin rows with round icons.
- Don't fake glass with a milky translucent rectangle, or hide the glass source with `visible: false`.
- Don't give lyrics a white halo.
- Don't add motion as decoration: in Mochy every loop shows something real (a setting, the services, the version).
Do:
- Do read `accentColor` from `win` and derive every control state from it at 12, 22, 26 or 45% alpha.
- Do put a 1px hairline on every card, row, chip and cover (white at 7% idle, 18% hover, accent at 45% active).
- (+5 more)
Map: references/Mochy-Music/
Map: references/swiftify/
Map: references/Mochy-Music
Map: references/
Full: .impeccable/design-full.md (read a section when you need its detail)

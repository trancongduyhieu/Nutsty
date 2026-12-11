import React from "react";
import { Easing, interpolate, useCurrentFrame } from "remotion";

// The app's own outline mark (assets/icons/nutsty-outline-symbolic.svg): a rounded square around
// three sound bars. The frame draws itself from `drawAt`, then the bars spring up and keep pulsing.
export const LogoMark: React.FC<{ size: number; drawAt?: number }> = ({ size, drawAt = 0 }) => {
  const f = useCurrentFrame();
  const draw = interpolate(f, [drawAt, drawAt + 24], [0, 1], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: Easing.bezier(0.65, 0, 0.35, 1),
  });
  const perimeter = 4 * 28 - 4 * 16 + 2 * Math.PI * 8; // rounded rect 28x28, r 8
  const bar = (i: number) => {
    const grow = interpolate(f, [drawAt + 14 + i * 4, drawAt + 30 + i * 4], [0, 1], {
      extrapolateLeft: "clamp",
      extrapolateRight: "clamp",
      easing: Easing.bezier(0.34, 1.56, 0.64, 1),
    });
    const pulse = 1 + 0.12 * Math.sin((f - drawAt) / 5 + i * 1.7) * Math.min(1, grow);
    return grow * pulse;
  };
  const bars = [
    { x: 9.6, h: 9 },
    { x: 14.5, h: 16 },
    { x: 19.4, h: 9 },
  ];
  return (
    <svg width={size} height={size} viewBox="0 0 32 32">
      <rect
        x={2}
        y={2}
        width={28}
        height={28}
        rx={8}
        fill="none"
        stroke="white"
        strokeWidth={2.6}
        strokeLinecap="round"
        strokeDasharray={perimeter}
        strokeDashoffset={perimeter * (1 - draw)}
      />
      {bars.map((b, i) => {
        const h = b.h * bar(i);
        return <rect key={i} x={b.x} y={16 - h / 2} width={3} height={Math.max(0, h)} rx={1.5} fill="white" />;
      })}
    </svg>
  );
};

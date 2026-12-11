import React from "react";
import { Composition } from "remotion";
import { Trailer, totalFrames } from "./Trailer";
import { Cinematic, cinematicFrames } from "./Cinematic";

export const RemotionRoot: React.FC = () => (
  <>
    <Composition id="Trailer-vi" component={Trailer} durationInFrames={totalFrames()} fps={30} width={1920} height={1080} defaultProps={{ lang: "vi" as const }} />
    <Composition id="Trailer-en" component={Trailer} durationInFrames={totalFrames()} fps={30} width={1920} height={1080} defaultProps={{ lang: "en" as const }} />
    <Composition id="Cinematic-vi" component={Cinematic} durationInFrames={cinematicFrames} fps={30} width={1920} height={1080} defaultProps={{ lang: "vi" as const }} />
    <Composition id="Cinematic-en" component={Cinematic} durationInFrames={cinematicFrames} fps={30} width={1920} height={1080} defaultProps={{ lang: "en" as const }} />
  </>
);

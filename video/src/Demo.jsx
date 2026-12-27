import { AbsoluteFill, Easing, Img, Sequence, interpolate, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { runners } from "../../website/runner-data.js";
import { Sprite } from "./Sprite.jsx";
import { phaseAt } from "./tempo.js";

const INK = "#eef0f4";
const MUTED = "#aab1bd";
const PAPER = "#15171b";
const BAR = "#262a31";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" };
const easeOut = Easing.bezier(0.16, 1, 0.3, 1);
const loadAt = (frame) => interpolate(frame, [20, 190], [0.05, 1], clamp);

const useRise = () => {
  const frame = useCurrentFrame();
  const progress = interpolate(frame, [0, 18], [0, 1], { ...clamp, easing: easeOut });
  return { opacity: progress, translate: `0px ${(1 - progress) * 28}px` };
};

const Heading = ({ children, note }) => (
  <div style={useRise()}>
    <div style={{ fontSize: 58, fontWeight: 650, lineHeight: 1.1, textWrap: "balance" }}>{children}</div>
    {note ? <div style={{ fontSize: 28, color: MUTED, marginTop: 22, lineHeight: 1.4 }}>{note}</div> : null}
  </div>
);

const runFrame = (runner, phase) => runners[runner].run[Math.floor(phase * 8) % 8];

const MenuBar = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return (
    <AbsoluteFill style={{ padding: 96, justifyContent: "center", gap: 72 }}>
      <Heading>The harder your Mac works, the faster it runs</Heading>
      <div style={{ background: BAR, borderRadius: 24, height: 220, display: "flex", alignItems: "center", justifyContent: "center", gap: 48 }}>
        <Sprite rows={runFrame("cat", phaseAt(frame, fps, loadAt))} scale={6} color={INK} />
        <div style={{ fontSize: 96, fontWeight: 600, fontVariantNumeric: "tabular-nums", width: 260, textAlign: "right" }}>
          {Math.round(loadAt(frame) * 100)}%
        </div>
      </div>
    </AbsoluteFill>
  );
};

const Shot = ({ file, width, title, note }) => (
  <AbsoluteFill style={{ padding: "0 96px", flexDirection: "row", alignItems: "center", gap: 72 }}>
    <div style={{ flex: 1 }}>
      <Heading note={note}>{title}</Heading>
    </div>
    <Img src={staticFile(file)} style={{ width, ...useRise() }} />
  </AbsoluteFill>
);

const Runners = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return (
    <AbsoluteFill style={{ padding: 96, justifyContent: "center", alignItems: "center", gap: 72, textAlign: "center" }}>
      <Heading note="Free and open source. macOS 14 or newer.">Zoomies</Heading>
      <div style={{ display: "flex", alignItems: "flex-end", gap: 96 }}>
        {["cat", "dog", "horse"].map((runner) => (
          <Sprite key={runner} rows={runFrame(runner, phaseAt(frame, fps, () => 0.6))} scale={5} color={INK} />
        ))}
      </div>
      <div style={{ fontSize: 28, color: MUTED }}>github.com/abylkhaiyrov/Zoomies</div>
    </AbsoluteFill>
  );
};

export const Demo = () => (
  <AbsoluteFill style={{ background: PAPER, color: INK, fontFamily: "-apple-system, system-ui, sans-serif" }}>
    <Sequence durationInFrames={210}>
      <MenuBar />
    </Sequence>
    <Sequence from={210} durationInFrames={180}>
      <Shot file="menu-en-dark.png" width={368} title="Click it for the numbers" note="Processor, memory, storage, battery, network and your own metrics. Sample values." />
    </Sequence>
    <Sequence from={390} durationInFrames={105}>
      <Shot file="settings.png" width={520} title="Pick a runner and its speed" note="Cat, dog, horse, or your own PNG frames." />
    </Sequence>
    <Sequence from={495}>
      <Runners />
    </Sequence>
  </AbsoluteFill>
);

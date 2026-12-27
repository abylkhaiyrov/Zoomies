const EXPONENT = 0.4;
const IDLE_ABOVE = 0.03;
const SLOW_CYCLES = 0.5;
const FAST_CYCLES = 3;

export const cyclesPerSecond = (load) => {
  const floor = IDLE_ABOVE ** EXPONENT;
  const progress = Math.min(Math.max((load ** EXPONENT - floor) / (1 - floor), 0), 1);
  return SLOW_CYCLES * (FAST_CYCLES / SLOW_CYCLES) ** progress;
};

export const phaseAt = (frame, fps, loadAt) => {
  let phase = 0;
  for (let step = 0; step < frame; step += 1) phase += cyclesPerSecond(loadAt(step)) / fps;
  return phase;
};

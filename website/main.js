import { runners } from "./runner-data.js";
import { startVoxelCat } from "./voxel-cat.js";

const FRAME_COUNT = 8;
const IDLE_BELOW = 0.02;
const IDLE_ABOVE = 0.03;
const EXPONENT = 0.4;
const SLOW_CYCLES = 0.5;
const FAST_CYCLES = 3;

const state = { load: 0.35, phase: 0, running: false, resting: false };

const sprite = document.querySelector("#sprite");
const slider = document.querySelector("#load");
const play = document.querySelector("#play");
const percent = document.querySelector("#percent");
const tempo = document.querySelector("#tempo");
const filmstrip = document.querySelector("#filmstrip");
const runnerCanvases = [...document.querySelectorAll("canvas[data-runner]")];
const shot = document.querySelector("#shot");

function cyclesPerSecond(load) {
  const floor = IDLE_ABOVE ** EXPONENT;
  const progress = Math.min(Math.max((load ** EXPONENT - floor) / (1 - floor), 0), 1);
  return SLOW_CYCLES * (FAST_CYCLES / SLOW_CYCLES) ** progress;
}

function draw(canvas, rows) {
  const context = canvas.getContext("2d");
  const size = Math.floor(Math.min(canvas.width / rows[0].length, canvas.height / rows.length));
  const left = Math.round((canvas.width - rows[0].length * size) / 2);
  const top = Math.round((canvas.height - rows.length * size) / 2);
  context.clearRect(0, 0, canvas.width, canvas.height);
  context.fillStyle = getComputedStyle(canvas).color;
  rows.forEach((row, y) => {
    [...row].forEach((cell, x) => {
      if (cell === "#") context.fillRect(left + x * size, top + y * size, size, size);
    });
  });
}

function currentFrame(runner) {
  const { run, idle } = runners[runner];
  if (state.resting) return idle[0];
  return run[Math.floor(state.phase * FRAME_COUNT) % FRAME_COUNT];
}

let voxel = null;
let lastFrame = null;

function render(force = false) {
  const frame = currentFrame("cat");
  if (!force && frame === lastFrame) return;
  lastFrame = frame;
  draw(sprite, frame);
  runnerCanvases.forEach((canvas) => draw(canvas, currentFrame(canvas.dataset.runner)));
  [...filmstrip.children].forEach((button, index) => {
    button.setAttribute("aria-current", String(frame === runners.cat.run[index]));
  });
  voxel?.show(frame);
}

function setLoad(value) {
  state.load = value;
  state.resting = state.resting ? value <= IDLE_ABOVE : value < IDLE_BELOW;
  percent.value = `${Math.round(value * 100)}%`;
  tempo.textContent = state.resting ? "resting" : `${cyclesPerSecond(value).toFixed(1)} strides per second`;
  render(true);
}

function setRunning(running) {
  state.running = running;
  play.textContent = running ? "Pause" : "Run";
  play.setAttribute("aria-pressed", String(running));
}

runners.cat.run.forEach((rows, index) => {
  const button = document.createElement("button");
  button.type = "button";
  button.setAttribute("aria-label", `Frame ${index + 1} of ${FRAME_COUNT}`);
  const canvas = document.createElement("canvas");
  canvas.width = 96;
  canvas.height = 72;
  button.append(canvas);
  button.addEventListener("click", () => {
    setRunning(false);
    state.resting = false;
    state.phase = index / FRAME_COUNT;
    render(true);
  });
  filmstrip.append(button);
  draw(canvas, rows);
});

slider.addEventListener("input", () => setLoad(slider.valueAsNumber / 100));
play.addEventListener("click", () => setRunning(!state.running));

document.querySelectorAll("input[name=appearance]").forEach((input) => {
  input.addEventListener("change", () => {
    shot.src = `../docs/images/menu-en-${input.value}.png`;
    shot.alt = `The Zoomies panel in ${input.value} appearance`;
  });
});

matchMedia("(prefers-color-scheme: dark)").addEventListener("change", () => {
  [...filmstrip.children].forEach((button, index) => draw(button.firstChild, runners.cat.run[index]));
  render(true);
  voxel?.recolor();
});

let previous = performance.now();
function tick(now) {
  const elapsed = Math.min((now - previous) / 1000, 0.1);
  previous = now;
  if (state.running && !state.resting) {
    state.phase = (state.phase + elapsed * cyclesPerSecond(state.load)) % 1;
    render();
  }
  requestAnimationFrame(tick);
}

setLoad(state.load);
requestAnimationFrame(tick);

startVoxelCat(document.querySelector("#voxel"))
  .then((model) => {
    voxel = model;
    render(true);
  })
  .catch(() => {
    const note = document.createElement("p");
    note.textContent = "The 3D view needs WebGL and a network connection to load Three.js.";
    document.querySelector("#voxel").replaceWith(note);
  });

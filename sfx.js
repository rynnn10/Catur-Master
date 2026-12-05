// Efek suara disintesis langsung (WebAudio): tanpa file, jalan offline.
let audioCtx = null;

function tone(freq, at, length, type = "sine", volume = 0.25, slideTo = freq) {
  const t = audioCtx.currentTime + at;
  const osc = audioCtx.createOscillator();
  const gain = audioCtx.createGain();
  osc.type = type;
  osc.frequency.setValueAtTime(freq, t);
  osc.frequency.exponentialRampToValueAtTime(slideTo, t + length);
  gain.gain.setValueAtTime(volume, t);
  gain.gain.exponentialRampToValueAtTime(0.001, t + length);
  osc.connect(gain).connect(audioCtx.destination);
  osc.start(t);
  osc.stop(t + length);
}

function noise(at, length, cutoff, volume) {
  const t = audioCtx.currentTime + at;
  const buffer = audioCtx.createBuffer(1, Math.ceil(audioCtx.sampleRate * length), audioCtx.sampleRate);
  const data = buffer.getChannelData(0);
  for (let i = 0; i < data.length; i++) data[i] = (Math.random() * 2 - 1) * (1 - i / data.length) ** 2;
  const source = audioCtx.createBufferSource();
  const filter = audioCtx.createBiquadFilter();
  const gain = audioCtx.createGain();
  source.buffer = buffer;
  filter.frequency.value = cutoff;
  gain.gain.value = volume;
  source.connect(filter).connect(gain).connect(audioCtx.destination);
  source.start(t);
}

const knock = (at) => {
  noise(at, 0.07, 1800, 0.7);
  tone(190, at, 0.1, "sine", 0.4, 90);
};
const notes = (list, gap, type, volume) => list.forEach((f, i) => tone(f, i * gap, gap * 2.2, type, volume));

const SFX = {
  click: () => tone(660, 0, 0.06, "triangle", 0.15, 990),
  select: () => tone(520, 0, 0.09, "sine", 0.2, 780),
  invalid: () => tone(150, 0, 0.16, "square", 0.08, 110),
  move: () => knock(0),
  castle: () => { knock(0); knock(0.14); },
  capture: () => { noise(0, 0.28, 3200, 0.8); tone(320, 0, 0.3, "sawtooth", 0.2, 45); },
  check: () => notes([880, 620, 880, 620], 0.1, "square", 0.1),
  promote: () => notes([523, 659, 784, 1047, 1319], 0.08, "triangle", 0.25),
  win: () => notes([523, 523, 784, 659, 784, 1047], 0.13, "triangle", 0.3),
  undo: () => tone(700, 0, 0.2, "sine", 0.2, 250),
};

function sfx(name) {
  const Ctx = window.AudioContext || window.webkitAudioContext;
  if (!Ctx) return;
  audioCtx ||= new Ctx();
  audioCtx.resume();
  SFX[name]();
}

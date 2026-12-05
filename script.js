// UI. Aturan catur & AI ada di rules.js.
const $ = (id) => document.getElementById(id);
const boardEl = $("chess-board");
const boardWrapper = document.querySelector(".board-wrapper");
const startMenu = $("start-menu");
const gameContainer = $("game-container");
const gameMenu = $("game-menu");
const promotionModal = $("promotion-modal");

const SAVE_KEY = "chess_game_v2";
const AI_DELAY = 450; // ms, jeda sebelum bot berpikir
// ︎ memaksa bentuk teks, supaya bidak tidak berubah jadi emoji di Windows/Android
const GLYPH = { K: "♚", Q: "♛", R: "♜", B: "♝", N: "♞", P: "♟" };
const POINTS = { P: 1, N: 3, B: 3, R: 5, Q: 9 };
const THEMES = ["", "wood-theme", "dark-theme", "green-theme", "blue-theme"];
const LEVELS = { easy: "Mudah", medium: "Sedang", hard: "Sulit" };
const colorName = (c) => (c === "w" ? "Putih" : "Hitam");

const sounds = {
  start: new Audio("gmmulai.mp3"),
  check: new Audio("skak.mp3"),
  mate: new Audio("skakmat.mp3"),
  win: new Audio("menang.wav"),
  lose: new Audio("kalah.mp3"),
  draw: new Audio("seri.mp3"),
};
const backsound = new Audio("backsound.mp3");
backsound.loop = true;
backsound.volume = 0.35;

let isSoundOn = localStorage.getItem("chess_sound") !== "off";
let themeIndex = Number(localStorage.getItem("chess_theme")) % THEMES.length || 0;
let playerColor = localStorage.getItem("chess_color") === "b" ? "b" : "w";
let game = null; // { state, history, captured, lastMove, mode, level, playerColor, over }
let is3d = localStorage.getItem("chess_3d") !== "off";
let selected = null;
let targets = [];
let aiTimer = null;
let checkTimer = null;

const isAiTurn = () => game.mode === "ai" && game.state.turn !== game.playerColor;

function playFx(name) {
  if (isSoundOn) sfx(name);
}

const buzz = (ms) => navigator.vibrate?.(ms);

// serpihan beterbangan dari elemen (makan bidak / menang)
function burst(el, count, spread) {
  const box = el.getBoundingClientRect();
  for (let i = 0; i < count; i++) {
    const bit = document.createElement("i");
    bit.className = "bit";
    bit.style.left = box.left + box.width / 2 + "px";
    bit.style.top = box.top + box.height / 2 + "px";
    bit.style.background = `hsl(${Math.random() * 360} 95% 60%)`;
    document.body.appendChild(bit);
    const angle = Math.random() * Math.PI * 2;
    const far = spread * (0.3 + Math.random());
    bit.animate(
      [
        { transform: "none", opacity: 1 },
        { transform: `translate(${Math.cos(angle) * far}px, ${Math.sin(angle) * far + spread / 2}px) rotate(${far * 5}deg)`, opacity: 0 },
      ],
      { duration: 600 + Math.random() * 800, easing: "cubic-bezier(.15,.7,.4,1)" }
    ).onfinish = () => bit.remove();
  }
}

function playSound(sound) {
  if (!isSoundOn) return;
  sound.currentTime = 0;
  sound.play().catch(() => {}); // browser menolak sebelum ada klik
}

function updateMusic() {
  if (isSoundOn && !document.hidden && !gameContainer.classList.contains("hidden")) backsound.play().catch(() => {});
  else backsound.pause();
}

function pieceEl(code) {
  const el = document.createElement("span");
  el.className = "piece " + (code[0] === "w" ? "white" : "black");
  el.textContent = GLYPH[code[1]] + "︎";
  return el;
}

// ---------- simpan / muat ----------
function save() {
  if (game.over) localStorage.removeItem(SAVE_KEY);
  else localStorage.setItem(SAVE_KEY, JSON.stringify(game));
}

function loadSaved() {
  try {
    const data = JSON.parse(localStorage.getItem(SAVE_KEY));
    return data?.state?.board?.length === 8 ? data : null;
  } catch {
    localStorage.removeItem(SAVE_KEY);
    return null;
  }
}

// ---------- tampilan ----------
function render(animate = false) {
  const { state, lastMove } = game;
  const flipped = game.playerColor === "b";
  const checked = inCheck(state.board, state.turn) ? state.turn + "K" : null;
  boardWrapper.classList.toggle("flipped", flipped);
  boardEl.innerHTML = "";

  for (let i = 0; i < 64; i++) {
    const n = flipped ? 63 - i : i;
    const row = Math.floor(n / 8);
    const col = n % 8;
    const square = document.createElement("div");
    square.className = "square " + ((row + col) % 2 ? "dark" : "light");
    square.dataset.row = row;
    square.dataset.col = col;
    const same = (s) => s && s.row === row && s.col === col;
    if (same(lastMove?.from)) square.classList.add("last-move-from");
    if (same(lastMove?.to)) square.classList.add("last-move-to");
    if (same(selected)) square.classList.add("selected");
    const code = state.board[row][col];
    if (code) {
      const piece = pieceEl(code);
      if (animate && same(lastMove?.to)) {
        const sign = flipped ? -1 : 1;
        piece.style.setProperty("--dx", sign * (lastMove.from.col - col));
        piece.style.setProperty("--dy", sign * (lastMove.from.row - row));
        piece.classList.add("slide");
      }
      square.appendChild(piece);
    }
    if (code && code === checked) square.classList.add("check");
    if (targets.some(same)) {
      const dot = document.createElement("div");
      dot.className = code ? "legal-move-dot capture" : "legal-move-dot";
      square.appendChild(dot);
    }
    boardEl.appendChild(square);
  }
  renderCaptured();
}

function renderCaptured() {
  const total = (list) => list.reduce((sum, p) => sum + POINTS[p[1]], 0);
  const diff = total(game.captured.b) - total(game.captured.w); // >0: putih unggul
  for (const [id, list, lead] of [
    ["white-captured", game.captured.b, diff],
    ["black-captured", game.captured.w, -diff],
  ]) {
    const el = $(id);
    el.innerHTML = `<small>${id === "white-captured" ? "Putih" : "Hitam"}</small>`;
    list.forEach((p) => el.appendChild(pieceEl(p)));
    if (lead > 0) el.insertAdjacentHTML("beforeend", `<b>+${lead}</b>`);
  }
}

function updateStatus(message) {
  const bar = $("status-bar");
  bar.textContent =
    message ||
    (isAiTurn() ? "Bot sedang berpikir…" : `Giliran ${colorName(game.state.turn)}`);
}

function updateColorIndicator() {
  $("color-indicator-icon").textContent = (playerColor === "w" ? "♔" : "♚") + "︎";
  $("color-indicator-text").textContent = colorName(playerColor);
}

function showStartMenu() {
  clearTimeout(aiTimer);
  for (const id of ["game-over-modal", "level-selection-modal", "guide-modal", "check-modal", "game-menu"])
    $(id).classList.add("hidden");
  gameContainer.classList.add("hidden");
  startMenu.classList.remove("hidden");
  updateMusic();
  updateColorIndicator();

  const saved = loadSaved();
  $("continue-game-btn").classList.toggle("hidden", !saved);
  $("continue-description").classList.toggle("hidden", !saved);
  if (saved)
    $("continue-description").textContent =
      saved.mode === "ai" ? `Mode: vs Bot (${LEVELS[saved.level]})` : "Mode: Pemain vs Pemain";
}

// ---------- alur permainan ----------
function openGame(data) {
  clearTimeout(aiTimer);
  game = data;
  selected = null;
  targets = [];
  for (const id of ["game-over-modal", "level-selection-modal", "check-modal", "game-menu"])
    $(id).classList.add("hidden");
  promotionModal.classList.add("hidden");
  startMenu.classList.add("hidden");
  gameContainer.classList.remove("hidden");
  save();
  render();
  updateStatus();
  updateMusic();
  scheduleAi();
}

function newGame(mode, level = "medium") {
  openGame({
    state: newState(),
    history: [],
    captured: { w: [], b: [] },
    lastMove: null,
    mode,
    level,
    playerColor,
    over: false,
  });
  playSound(sounds.start);
}

function scheduleAi() {
  clearTimeout(aiTimer);
  if (game.over || !isAiTurn()) return;
  aiTimer = setTimeout(() => {
    const move = bestMove(game.state, game.level);
    if (move) commitMove(move.from, move.to);
  }, AI_DELAY);
}

function commitMove(from, to, promo = "Q") {
  const { captured: taken, ...next } = applyMove(game.state, from, to, promo);
  game.history.push({ state: game.state, captured: game.captured, lastMove: game.lastMove });
  if (taken)
    game.captured = { ...game.captured, [taken[0]]: [...game.captured[taken[0]], taken] };
  const piece = game.state.board[from.row][from.col];
  const castled = piece[1] === "K" && Math.abs(to.col - from.col) === 2;
  const promoted = piece[1] === "P" && (to.row === 0 || to.row === 7);
  game.state = next;
  game.lastMove = { from, to };
  selected = null;
  targets = [];

  const key = positionKey(next);
  const repeated = game.history.filter((h) => positionKey(h.state) === key).length >= 2;
  const result = gameResult(next) || (repeated ? "repetition" : null);
  game.over = Boolean(result);
  save();
  render(true);
  updateStatus();
  playFx(promoted ? "promote" : taken ? "capture" : castled ? "castle" : "move");
  if (taken) {
    burst(boardEl.querySelector(`[data-row="${to.row}"][data-col="${to.col}"]`), 22, 90);
    buzz(40);
  }

  if (result) endGame(result);
  else {
    if (inCheck(next.board, next.turn)) showCheckPopup();
    scheduleAi();
  }
}

function showCheckPopup() {
  clearTimeout(checkTimer);
  $("check-modal").classList.remove("hidden");
  playSound(sounds.check);
  playFx("check");
  buzz([60, 50, 60]);
  checkTimer = setTimeout(() => $("check-modal").classList.add("hidden"), 900);
}

function endGame(result) {
  const winner = game.state.turn === "w" ? "b" : "w";
  let title = "Hasil Seri!";
  let message = {
    stalemate: "Pat (stalemate): tidak ada langkah sah.",
    material: "Bidak tersisa tidak cukup untuk skakmat.",
    fifty: "Aturan 50 langkah.",
    repetition: "Posisi yang sama terulang tiga kali.",
  }[result];
  let sound = sounds.draw;
  let celebrate = false;

  if (result === "checkmate") {
    const vsAi = game.mode === "ai";
    const won = !vsAi || winner === game.playerColor;
    title = vsAi ? (won ? "Selamat!" : "Kamu Kalah") : "Skakmat!";
    message = `${colorName(winner)} memenangkan permainan.`;
    sound = won ? sounds.win : sounds.lose;
    celebrate = won;
    playSound(sounds.mate);
  }
  $("game-over-title").textContent = title;
  $("game-over-message").textContent = message;
  updateStatus("Permainan selesai");
  // beri waktu melihat posisi akhir
  aiTimer = setTimeout(() => {
    $("game-over-modal").classList.remove("hidden");
    document.querySelector(".trophy").classList.toggle("hidden", !celebrate);
    playSound(sound);
    if (celebrate) {
      playFx("win");
      burst($("game-over-title"), 140, 320);
    }
  }, 900);
}

function askPromotion(from, to) {
  const choices = document.querySelector(".promotion-choices");
  choices.innerHTML = "";
  for (const type of ["Q", "R", "B", "N"]) {
    const button = document.createElement("button");
    button.className = "promotion-piece";
    button.setAttribute("aria-label", "Promosi " + type);
    button.appendChild(pieceEl(game.state.turn + type));
    button.onclick = () => {
      promotionModal.classList.add("hidden");
      commitMove(from, to, type);
    };
    choices.appendChild(button);
  }
  promotionModal.classList.remove("hidden");
}

function handleSquareClick(e) {
  const square = e.target.closest(".square");
  if (!square || game.over || isAiTurn()) return;
  const row = Number(square.dataset.row);
  const col = Number(square.dataset.col);

  if (selected && targets.some((t) => t.row === row && t.col === col)) {
    const from = selected;
    const isPawn = game.state.board[from.row][from.col][1] === "P";
    if (isPawn && (row === 0 || row === 7)) askPromotion(from, { row, col });
    else commitMove(from, { row, col });
    return;
  }
  const own = game.state.board[row][col]?.[0] === game.state.turn;
  const again = selected?.row === row && selected?.col === col;
  if (own && !again) playFx("select");
  else if (selected && !again) playFx("invalid");
  selected = own && !again ? { row, col } : null;
  targets = selected ? legalMoves(game.state, row, col) : [];
  render();
}

function undo() {
  // vs bot: mundur sampai posisi giliran pemain
  let index = game.history.length - 1;
  while (index >= 0 && game.mode === "ai" && game.history[index].state.turn !== game.playerColor)
    index--;
  if (game.over || index < 0) {
    updateStatus("Tidak ada langkah untuk dibatalkan.");
    return;
  }
  const previous = game.history[index];
  game.history.length = index;
  openGame({ ...game, ...previous });
  playFx("undo");
  updateStatus(`Langkah dibatalkan. Giliran ${colorName(game.state.turn)}.`);
}

function swapColor() {
  const playing = !gameContainer.classList.contains("hidden");
  if (playing && game.history.length && !confirm("Ganti warna akan memulai ulang permainan. Lanjut?"))
    return;
  playerColor = playerColor === "w" ? "b" : "w";
  localStorage.setItem("chess_color", playerColor);
  updateColorIndicator();
  if (playing) newGame(game.mode, game.level);
}

async function shareResult() {
  // di aplikasi Android: bagikan teks lewat menu share bawaan
  if (window.AndroidApp) return AndroidApp.share(`Catur Master: ${$("game-over-message").textContent}`);
  const modal = $("game-over-modal");
  modal.classList.add("hidden");
  document.body.classList.add("capturing"); // html2canvas tidak paham 3D & gradasi teks
  try {
    const canvas = await html2canvas(boardWrapper, { scale: 2 });
    const blob = await new Promise((resolve) => canvas.toBlob(resolve, "image/png"));
    const file = new File([blob], "hasil_catur.png", { type: "image/png" });
    if (navigator.canShare?.({ files: [file] })) {
      await navigator.share({ title: "Hasil Permainan Catur", text: $("game-over-message").textContent, files: [file] });
    } else {
      const link = document.createElement("a");
      link.href = URL.createObjectURL(blob);
      link.download = file.name;
      link.click();
      setTimeout(() => URL.revokeObjectURL(link.href), 1000);
    }
  } catch (error) {
    if (error.name !== "AbortError") alert("Gagal membagikan hasil. Coba lagi.");
  } finally {
    document.body.classList.remove("capturing");
    modal.classList.remove("hidden");
  }
}

function applySettings() {
  document.body.classList.remove(...THEMES.filter(Boolean));
  if (THEMES[themeIndex]) document.body.classList.add(THEMES[themeIndex]);
  const label = (id, icon, text) => ($(id).innerHTML = `<svg class="icon"><use href="#i-${icon}"/></svg> ${text}`);
  label("menu-sound-btn", isSoundOn ? "sound" : "mute", "Suara: " + (isSoundOn ? "Nyala" : "Mati"));
  label("menu-3d-btn", "cube", "Tampilan: " + (is3d ? "3D" : "2D"));
  document.body.classList.toggle("three-d", is3d);
}

// ---------- event ----------
$("play-vs-player-btn").onclick = () => newGame("player");
$("show-ai-levels-btn").onclick = () => $("level-selection-modal").classList.remove("hidden");
document.querySelectorAll(".ai-level-btn").forEach((button) => {
  button.onclick = () => newGame("ai", button.dataset.level);
});
document.querySelectorAll(".close-modal-btn").forEach((button) => {
  button.onclick = () => button.closest(".modal-overlay").classList.add("hidden");
});
$("guide-btn").onclick = $("menu-guide-btn").onclick = () => {
  gameMenu.classList.add("hidden");
  $("guide-modal").classList.remove("hidden");
};
$("menu-3d-btn").onclick = () => {
  is3d = !is3d;
  localStorage.setItem("chess_3d", is3d ? "on" : "off");
  applySettings();
};
document.addEventListener("click", (e) => {
  if (e.target.closest("button")) playFx("click");
}, true);
$("continue-game-btn").onclick = () => openGame(loadSaved());
$("color-indicator").onclick = swapColor;
$("swap-color-btn").onclick = swapColor;
$("undo-btn").onclick = undo;
$("theme-btn").onclick = () => {
  themeIndex = (themeIndex + 1) % THEMES.length;
  localStorage.setItem("chess_theme", themeIndex);
  applySettings();
};
$("menu-toggle-btn").onclick = () => gameMenu.classList.toggle("hidden");
document.addEventListener("click", (e) => {
  if (!e.target.closest(".menu-container")) gameMenu.classList.add("hidden");
});
$("menu-home-btn").onclick = showStartMenu;
$("menu-reset-btn").onclick = () => newGame(game.mode, game.level);
$("menu-sound-btn").onclick = () => {
  isSoundOn = !isSoundOn;
  localStorage.setItem("chess_sound", isSoundOn ? "on" : "off");
  applySettings();
  updateMusic();
};
$("play-again-btn").onclick = () => newGame(game.mode, game.level);
$("main-menu-btn").onclick = showStartMenu;
$("share-btn").onclick = shareResult;
promotionModal.onclick = (e) => {
  if (e.target === promotionModal) promotionModal.classList.add("hidden"); // batal promosi
};
boardEl.onclick = handleSquareClick;

// ---------- aplikasi ----------
document.addEventListener("visibilitychange", updateMusic);

// tombol kembali Android; false = keluar aplikasi
function onBack() {
  const open = ["promotion-modal", "guide-modal", "level-selection-modal"].find((id) => !$(id).classList.contains("hidden"));
  if (open) $(open).classList.add("hidden");
  else if (!gameContainer.classList.contains("hidden")) showStartMenu();
  else return false;
  return true;
}

// ---------- PWA ----------
let installPrompt = null;
addEventListener("beforeinstallprompt", (e) => {
  e.preventDefault();
  installPrompt = e;
  $("install-btn").classList.remove("hidden");
});
addEventListener("appinstalled", () => $("install-btn").classList.add("hidden"));
$("install-btn").onclick = async () => {
  await installPrompt?.prompt();
  installPrompt = null;
  $("install-btn").classList.add("hidden");
};
if ("serviceWorker" in navigator && location.protocol !== "file:")
  navigator.serviceWorker.register("sw.js");

// bidak melayang di latar belakang
for (let i = 0; i < 16; i++) {
  const ghost = document.createElement("span");
  ghost.textContent = Object.values(GLYPH)[i % 6] + "\uFE0E";
  ghost.style.cssText = `left:${Math.random() * 95}%;font-size:${1.5 + Math.random() * 3.5}rem;` +
    `animation-duration:${14 + Math.random() * 18}s;animation-delay:-${Math.random() * 30}s`;
  $("scene").appendChild(ghost);
}
applySettings();
showStartMenu();

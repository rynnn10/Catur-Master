// Aturan catur + AI. Murni (tanpa DOM), dipakai browser dan test.js.
// state = { board, turn, castling, ep, half }

const VALUES = { P: 100, N: 320, B: 330, R: 500, Q: 900, K: 0 };
const KNIGHT = [[-2, -1], [-2, 1], [-1, -2], [-1, 2], [1, -2], [1, 2], [2, -1], [2, 1]];
const DIAG = [[-1, -1], [-1, 1], [1, -1], [1, 1]];
const LINE = [[-1, 0], [1, 0], [0, -1], [0, 1]];
const AROUND = [...DIAG, ...LINE];

const onBoard = (r, c) => r >= 0 && r < 8 && c >= 0 && c < 8;
const other = (color) => (color === "w" ? "b" : "w");

function newState() {
  const back = ["R", "N", "B", "Q", "K", "B", "N", "R"];
  const empty = () => Array(8).fill(null);
  return {
    board: [
      back.map((p) => "b" + p),
      Array(8).fill("bP"),
      empty(), empty(), empty(), empty(),
      Array(8).fill("wP"),
      back.map((p) => "w" + p),
    ],
    turn: "w",
    castling: { w: { k: true, q: true }, b: { k: true, q: true } },
    ep: null,
    half: 0,
  };
}

function isAttacked(board, r, c, by) {
  const at = (dr, dc) => (onBoard(r + dr, c + dc) ? board[r + dr][c + dc] : null);
  const pawnRow = by === "w" ? 1 : -1;
  if (at(pawnRow, -1) === by + "P" || at(pawnRow, 1) === by + "P") return true;
  if (KNIGHT.some(([dr, dc]) => at(dr, dc) === by + "N")) return true;
  if (AROUND.some(([dr, dc]) => at(dr, dc) === by + "K")) return true;
  const ray = (dirs, types) =>
    dirs.some(([dr, dc]) => {
      for (let y = r + dr, x = c + dc; onBoard(y, x); y += dr, x += dc) {
        const p = board[y][x];
        if (p) return p[0] === by && types.includes(p[1]);
      }
      return false;
    });
  return ray(LINE, "RQ") || ray(DIAG, "BQ");
}

function inCheck(board, color) {
  for (let r = 0; r < 8; r++) {
    const c = board[r].indexOf(color + "K");
    if (c >= 0) return isAttacked(board, r, c, other(color));
  }
  return false;
}

function pseudoMoves(s, r, c) {
  const { board } = s;
  const color = board[r][c][0];
  const type = board[r][c][1];
  const moves = [];
  const add = (row, col) => moves.push({ row, col });
  const free = (y, x) => onBoard(y, x) && board[y][x]?.[0] !== color;

  if (type === "P") {
    const d = color === "w" ? -1 : 1;
    if (onBoard(r + d, c) && !board[r + d][c]) {
      add(r + d, c);
      if (r === (color === "w" ? 6 : 1) && !board[r + 2 * d][c]) add(r + 2 * d, c);
    }
    for (const x of [c - 1, c + 1]) {
      if (!onBoard(r + d, x)) continue;
      const target = board[r + d][x];
      const enPassant = s.ep && color === s.turn && s.ep.row === r + d && s.ep.col === x;
      if ((target && target[0] !== color) || enPassant) add(r + d, x);
    }
  } else if (type === "N" || type === "K") {
    for (const [dr, dc] of type === "N" ? KNIGHT : AROUND)
      if (free(r + dr, c + dc)) add(r + dr, c + dc);
    const home = color === "w" ? 7 : 0;
    const foe = other(color);
    if (type === "K" && r === home && c === 4 && !isAttacked(board, r, 4, foe)) {
      const rights = s.castling[color];
      const rook = color + "R";
      if (rights.k && board[r][7] === rook && !board[r][5] && !board[r][6] &&
          !isAttacked(board, r, 5, foe)) add(r, 6);
      if (rights.q && board[r][0] === rook && !board[r][1] && !board[r][2] && !board[r][3] &&
          !isAttacked(board, r, 3, foe)) add(r, 2);
    }
  } else {
    const dirs = type === "R" ? LINE : type === "B" ? DIAG : AROUND;
    for (const [dr, dc] of dirs) {
      for (let y = r + dr, x = c + dc; free(y, x); y += dr, x += dc) {
        add(y, x);
        if (board[y][x]) break;
      }
    }
  }
  return moves;
}

function applyMove(s, from, to, promo = "Q") {
  const board = s.board.map((row) => row.slice());
  const piece = board[from.row][from.col];
  const color = piece[0];
  let captured = board[to.row][to.col];
  if (piece[1] === "P" && from.col !== to.col && !captured) {
    captured = board[from.row][to.col]; // en passant
    board[from.row][to.col] = null;
  }
  if (piece[1] === "K" && Math.abs(to.col - from.col) === 2) {
    const [rookFrom, rookTo] = to.col === 6 ? [7, 5] : [0, 3];
    board[from.row][rookTo] = board[from.row][rookFrom];
    board[from.row][rookFrom] = null;
  }
  const promoted = piece[1] === "P" && (to.row === 0 || to.row === 7);
  board[to.row][to.col] = promoted ? color + promo : piece;
  board[from.row][from.col] = null;

  const castling = { w: { ...s.castling.w }, b: { ...s.castling.b } };
  if (piece[1] === "K") castling[color] = { k: false, q: false };
  // benteng yang pindah ATAU dimakan menghilangkan hak rokade
  for (const sq of [from, to]) {
    if (sq.row !== 0 && sq.row !== 7) continue;
    const side = sq.row === 7 ? "w" : "b";
    if (sq.col === 0) castling[side].q = false;
    if (sq.col === 7) castling[side].k = false;
  }
  const double = piece[1] === "P" && Math.abs(to.row - from.row) === 2;
  return {
    board,
    turn: other(color),
    castling,
    ep: double ? { row: (from.row + to.row) / 2, col: from.col } : null,
    half: piece[1] === "P" || captured ? 0 : s.half + 1,
    captured,
  };
}

function legalMoves(s, r, c) {
  const color = s.board[r][c][0];
  return pseudoMoves(s, r, c).filter(
    (to) => !inCheck(applyMove(s, { row: r, col: c }, to).board, color)
  );
}

function allMoves(s) {
  const moves = [];
  for (let r = 0; r < 8; r++)
    for (let c = 0; c < 8; c++)
      if (s.board[r][c]?.[0] === s.turn)
        for (const to of legalMoves(s, r, c)) moves.push({ from: { row: r, col: c }, to });
  return moves;
}

function insufficientMaterial(board) {
  const rest = board.flat().filter((p) => p && p[1] !== "K");
  return rest.length === 0 || (rest.length === 1 && "BN".includes(rest[0][1]));
}

function gameResult(s) {
  if (allMoves(s).length === 0) return inCheck(s.board, s.turn) ? "checkmate" : "stalemate";
  if (insufficientMaterial(s.board)) return "material";
  if (s.half >= 100) return "fifty";
  return null;
}

const positionKey = (s) => JSON.stringify([s.board, s.turn, s.castling, s.ep]);

// ---------- AI: negamax + alpha-beta ----------
function evaluate(s) {
  let score = 0;
  for (let r = 0; r < 8; r++)
    for (let c = 0; c < 8; c++) {
      const p = s.board[r][c];
      if (!p) continue;
      const center = 7 - (Math.abs(r - 3.5) + Math.abs(c - 3.5)); // 0..6
      let v = VALUES[p[1]];
      if (p[1] === "P") v += (p[0] === "w" ? 6 - r : r - 1) * 8 + center * 2;
      else if (p[1] === "N" || p[1] === "B") v += center * 6;
      else if (p[1] === "K") v -= center * 4;
      score += p[0] === s.turn ? v : -v;
    }
  return score;
}

function orderedMoves(s) {
  const gain = (m) => {
    const victim = s.board[m.to.row][m.to.col];
    return victim ? 10 * VALUES[victim[1]] - VALUES[s.board[m.from.row][m.from.col][1]] + 10000 : 0;
  };
  return allMoves(s).sort((a, b) => gain(b) - gain(a));
}

function search(s, depth, alpha, beta) {
  if (depth === 0) return evaluate(s);
  const moves = orderedMoves(s);
  if (moves.length === 0) return inCheck(s.board, s.turn) ? -100000 - depth : 0;
  for (const m of moves) {
    const score = -search(applyMove(s, m.from, m.to), depth - 1, -beta, -alpha);
    if (score >= beta) return beta;
    if (score > alpha) alpha = score;
  }
  return alpha;
}

// ponytail: jalan di main thread; pindah ke Web Worker kalau depth > 4
function bestMove(s, level) {
  const moves = orderedMoves(s);
  const random = (list) => list[Math.floor(Math.random() * list.length)] || null;
  if (level === "easy") return random(moves);
  const depth = level === "hard" ? 4 : 3;
  let best = -Infinity;
  let picks = [];
  for (const m of moves) {
    // jendela -(best-1) supaya langkah yang sama kuat tetap terhitung persis
    const score = -search(applyMove(s, m.from, m.to), depth - 1, -Infinity, -(best - 1));
    if (score > best) [best, picks] = [score, [m]];
    else if (score === best) picks.push(m);
  }
  return random(picks);
}

if (typeof module !== "undefined")
  module.exports = { newState, applyMove, legalMoves, allMoves, inCheck, gameResult, bestMove };

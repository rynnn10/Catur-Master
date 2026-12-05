// jalankan: node test.js
const assert = require("assert");
const R = require("./rules.js");

const perft = (s, d) =>
  d === 0 ? 1 : R.allMoves(s).reduce((n, m) => n + perft(R.applyMove(s, m.from, m.to), d - 1), 0);

function fromFen(fen) {
  const [rows, turn, castle] = fen.split(" ");
  const s = R.newState();
  s.board = rows.split("/").map((row) =>
    [...row].flatMap((ch) =>
      /\d/.test(ch)
        ? Array(+ch).fill(null)
        : [(ch === ch.toUpperCase() ? "w" : "b") + ch.toUpperCase()]
    )
  );
  s.turn = turn;
  s.castling = {
    w: { k: castle.includes("K"), q: castle.includes("Q") },
    b: { k: castle.includes("k"), q: castle.includes("q") },
  };
  return s;
}

// angka perft standar: membuktikan rokade, en passant, pin, skak benar
assert.strictEqual(perft(R.newState(), 3), 8902);
assert.strictEqual(perft(fromFen("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq"), 3), 97862);
assert.strictEqual(perft(fromFen("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w -"), 4), 43238);

// AI menemukan skakmat satu langkah
const mate = fromFen("6k1/5ppp/8/8/8/8/5PPP/R5K1 w -");
const m = R.bestMove(mate, "hard");
assert.strictEqual(R.gameResult(R.applyMove(mate, m.from, m.to)), "checkmate");

assert.strictEqual(R.gameResult(fromFen("7k/5Q2/6K1/8/8/8/8/8 b -")), "stalemate");
assert.strictEqual(R.gameResult(fromFen("7k/8/6K1/8/8/8/8/8 b -")), "material");

console.time("AI hard, posisi tengah");
R.bestMove(fromFen("r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/2N2N2/PPPP1PPP/R1BQK2R w KQkq"), "hard");
console.timeEnd("AI hard, posisi tengah");
console.log("OK");

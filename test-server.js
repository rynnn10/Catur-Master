// jalankan: node test-server.js  (server GAS dijalankan dengan layanan Google tiruan)
const assert = require("assert");
const fs = require("fs");
const vm = require("vm");

function loadServer() {
  const cache = new Map();
  const props = new Map();
  const context = vm.createContext({
    LockService: { getScriptLock: () => ({ waitLock() {}, releaseLock() {} }) },
    CacheService: { getScriptCache: () => ({ get: (k) => cache.get(k) || null, put: (k, v) => cache.set(k, v) }) },
    PropertiesService: {
      getScriptProperties: () => ({
        getProperty: (k) => props.get(k) || null,
        setProperty: (k, v) => props.set(k, v),
        getProperties: () => Object.fromEntries(props),
      }),
    },
    ContentService: {
      MimeType: { JSON: "json" },
      createTextOutput: (text) => ({ text, setMimeType() { return this; } }),
    },
  });
  for (const file of ["rules.js", "server/Code.gs"])
    vm.runInContext(fs.readFileSync(__dirname + "/" + file, "utf8"), context, { filename: file });
  return { context, cache };
}
module.exports = loadServer;
if (require.main !== module) return;

const { context, cache } = loadServer();
const call = (p) => JSON.parse(context.doGet({ parameter: p }).text);
const A = "a".repeat(20), B = "b".repeat(20), C = "c".repeat(20);
// petak "e2" -> baris*8+kolom
const sq = (s) => (8 - Number(s[1])) * 8 + "abcdefgh".indexOf(s[0]);
const mv = (text, promo = 0) => sq(text.slice(0, 2)) | (sq(text.slice(2)) << 6) | (promo << 12);

const room = call({ action: "create", id: A, name: "Ana" }).room;
assert.match(room, /^\d{5}$/);
assert.strictEqual(call({ action: "join", id: A, name: "Ana", room }).error, "full");
assert.strictEqual(call({ action: "join", id: B, name: "<Budi>", room }).black, "Budi");
assert.strictEqual(call({ action: "state", id: C, room }).error, "player");
assert.strictEqual(call({ action: "join", id: C, name: "Cici", room }).error, "full");
assert.deepStrictEqual([call({ action: "watch", id: C, room }).color, call({ action: "watch", id: C, room }).black], ["s", "Budi"]);
assert.strictEqual(call({ action: "move", id: B, room, n: 0, move: mv("e7e5") }).error, "turn");
assert.strictEqual(call({ action: "move", id: A, room, n: 0, move: mv("e2e5") }).error, "illegal");
assert.strictEqual(call({ action: "move", id: A, room, n: 0, move: mv("e2e4", 5) }).error, "illegal");

// skakmat 6 setengah-langkah: 1.a3 e5 2.f3 a6 3.g4 Qh4#
const game = ["a2a3", "e7e5", "f2f3", "a7a6", "g2g4", "d8h4"];
let last;
game.forEach((m, i) => {
  last = call({ action: "move", id: i % 2 ? B : A, room, n: i, move: mv(m) });
  assert.ok(last.ok, m + " " + last.error);
});
assert.deepStrictEqual([last.status, last.result, last.winner], ["done", "checkmate", "b"]);
assert.strictEqual(call({ action: "move", id: A, room, n: 6, move: mv("e2e3") }).error, "over");
let top = call({ action: "top", id: A }).top;
assert.deepStrictEqual(top.map((p) => [p.n, p.s, p.me]), [["Budi", 30, false], ["Ana", 2, true]]);

// menyerah sebelum 6 setengah-langkah tidak memberi skor
const quick = call({ action: "create", id: A, name: "Ana" }).room;
call({ action: "join", id: B, name: "Budi", room: quick });
assert.strictEqual(call({ action: "leave", id: A, room: quick }).winner, "b");
assert.strictEqual(call({ action: "top", id: A }).top[0].s, 30);

// lawan menghilang: yang masih ada menang
const idle = call({ action: "create", id: A, name: "Ana" }).room;
call({ action: "join", id: B, name: "Budi", room: idle });
const stored = JSON.parse(cache.get("r:" + idle));
stored.seen.b -= 200000;
cache.set("r:" + idle, JSON.stringify(stored));
assert.deepStrictEqual([call({ action: "state", id: A, room: idle }).result], ["timeout"]);
console.log("Server OK");

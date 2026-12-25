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
        deleteProperty: (k) => props.delete(k),
      }),
    },
    Utilities: {
      DigestAlgorithm: { SHA_256: "sha256" },
      computeDigest: (name, text) => [...require("crypto").createHash(name).update(text).digest()],
      base64Encode: (bytes) => Buffer.from(bytes).toString("base64"),
      getUuid: () => require("crypto").randomUUID(),
    },
    // token tiruan = isi JSON-nya sendiri
    UrlFetchApp: {
      fetch: (url) => ({ getResponseCode: () => 200, getContentText: () => decodeURIComponent(url.split("id_token=")[1]) }),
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
assert.deepStrictEqual(call({ action: "state", id: A, room }).watchers, [{ n: "Pemain", c: "" }]);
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
// jam: berjalan sesudah langkah pertama, ditambah tiap langkah, habis = kalah
const timed = call({ action: "create", id: A, name: "Ana", clock: "1" }).room;
call({ action: "join", id: B, name: "Budi", room: timed });
let tick = call({ action: "move", id: A, room: timed, n: 0, move: mv("e2e4") });
assert.deepStrictEqual([tick.tc, tick.clock[0]], [1, 180000]);
const later = (ms) => {
  const room = JSON.parse(cache.get("r:" + timed));
  room.turnAt -= ms;
  cache.set("r:" + timed, JSON.stringify(room));
};
later(5000);
tick = call({ action: "move", id: B, room: timed, n: 1, move: mv("e7e5") });
assert.ok(tick.clock[1] > 176000 && tick.clock[1] <= 177000, String(tick.clock[1]));
later(181000);
tick = call({ action: "state", id: B, room: timed });
assert.deepStrictEqual([tick.result, tick.winner, tick.clock[0]], ["flag", "b", 0]);
// profil, ID teman, permintaan, pemulihan
const D = "d".repeat(20), E = "e".repeat(20);
const dina = call({ action: "profile_save", id: D, name: "Dina", avatar: "3", provinsi: "DI Yogyakarta", kota: "Sleman", stat: '{"menang":2}' });
assert.match(dina.code, /^[A-Z2-9]{8}$/);
const eko = call({ action: "friends", id: E, name: "Eko" });
assert.notStrictEqual(eko.code, dina.code);
assert.strictEqual(call({ action: "friend_add", id: E, name: "Eko", friend: eko.code }).error, "self");
assert.strictEqual(call({ action: "friend_add", id: E, name: "Eko", friend: "ZZZZZZZZ" }).error, "nofriend");
assert.deepStrictEqual(call({ action: "friend_add", id: E, name: "Eko", friend: dina.code.toLowerCase() }).friends, []);
let seen = call({ action: "friends", id: D, name: "Dina" });
assert.deepStrictEqual(seen.requests.map((r) => r.n), ["Eko"]);
seen = call({ action: "friend_accept", id: D, name: "Dina", friend: eko.code });
assert.deepStrictEqual([seen.friends.map((f) => f.n), seen.requests], [["Eko"], []]);
const card = call({ action: "friends", id: E, name: "Eko" }).friends[0];
assert.deepStrictEqual([card.n, card.a, card.k], ["Dina", 3, "Sleman"]);
assert.ok(!JSON.stringify(card).includes(D), "id rahasia tidak boleh bocor");
assert.deepStrictEqual(call({ action: "profile_get", id: D }).profile.st, '{"menang":2}');
assert.strictEqual(call({ action: "profile_get", id: "f".repeat(20) }).profile, null);
// karakter tidak boleh sama, warna diundi bila diminta
const seats = new Set();
for (let i = 0; i < 40; i++) {
  const code = call({ action: "create", id: C, name: "Cici", char: "2" }).room;
  const joined = call({ action: "join", id: D, name: "Dina", char: "2", spin: "1", room: code });
  assert.deepStrictEqual([joined.wk, joined.bk].sort(), [2, 3]);
  const creator = call({ action: "state", id: C, room: code });
  assert.notStrictEqual(creator.color, joined.color);
  assert.strictEqual(creator.color === "w" ? creator.wk : creator.bk, 2, "karakter ikut pemiliknya");
  seats.add(joined.color);
}
assert.strictEqual(seats.size, 2, "warna benar-benar diundi");

// foto, kunjungan profil, ID lawan, dan pesan di room
call({ action: "profile_save", id: D, name: "Dina", avatar: "-1", foto: "QUJD" });
const visit = call({ action: "view", id: E, name: "Eko", friend: dina.code });
assert.deepStrictEqual([visit.profile.p, visit.profile.l, visit.friend, visit.pending], ["QUJD", 0, true, false]);
assert.ok(!JSON.stringify(visit).includes(D), "id rahasia tidak boleh bocor");
assert.strictEqual(call({ action: "view", id: E, friend: "ZZZZZZZZ" }).error, "nofriend");
const talk = call({ action: "create", id: D, name: "Dina", code: dina.code }).room;
assert.strictEqual(call({ action: "join", id: E, name: "Eko", code: eko.code, room: talk }).wc, dina.code);
call({ action: "chat", id: E, room: talk, k: "1", emo: "2", text: "halo <b>" });
assert.deepStrictEqual(call({ action: "state", id: D, room: talk }).chat, [{ k: "1", c: "b", e: 2, t: "halo b" }]);
assert.strictEqual(call({ action: "chat", id: C, room: talk, emo: "0" }).error, "player");
assert.deepStrictEqual(call({ action: "friend_remove", id: D, name: "Dina", friend: eko.code }).friends, []);
assert.deepStrictEqual(call({ action: "friends", id: E, name: "Eko" }).friends, []);
const look = call({ action: "create", id: C, name: "Cici", theme: "3", venue: "2" }).room;
const guest = call({ action: "join", id: D, name: "Dina", theme: "1", venue: "0", room: look });
assert.deepStrictEqual([guest.theme, guest.venue, call({ action: "watch", id: E, room: look }).theme], [3, 2, 3]);
assert.deepStrictEqual(call({ action: "top", id: D }).top.map((p) => p.n).sort(), ["Ana", "Budi"]);
// akun: daftar di satu perangkat, masuk di perangkat lain
{
  const H = "h".repeat(20), W = "w".repeat(20);
  const login = { user: "Riyan.1", pass: "rahasia123" };
  assert.strictEqual(call({ action: "account_register", id: H, ...login, pass: "pendek" }).error, "short");
  assert.strictEqual(call({ action: "account_register", id: H, ...login }).id, H);
  assert.strictEqual(call({ action: "account_register", id: W, ...login }).error, "taken");
  assert.strictEqual(call({ action: "account_login", id: W, ...login }).id, H);
  assert.strictEqual(call({ action: "account_sync", id: W, data: "{}" }).error, "login");
  const sync = (data) => call({ action: "account_sync", id: H, data: JSON.stringify(data) }).data;
  sync({ t: 100, nama: "Riyan", avatar: 3, stat: { menang: 5 } });
  const other = sync({ t: 0, nama: "Pemain", stat: { menang: 1, seri: 2 } }); // perangkat baru: server menang
  assert.deepStrictEqual([other.nama, other.avatar, other.stat], ["Riyan", 3, { menang: 5, seri: 2 }]);
  call({ action: "profile_save", id: H, name: "Riyan", avatar: "3", stat: '{"menang":1}' });
  assert.strictEqual(sync({ t: 0 }).stat.menang, 5);
  for (let i = 0; i < 5; i++) assert.strictEqual(call({ action: "account_login", id: W, ...login, pass: "salahsalah" }).error, "login");
  assert.strictEqual(call({ action: "account_login", id: W, ...login }).error, "wait");
  cache.delete("x:riyan.1");
  // Google: halaman login mengirim token, game menanyai sampai selesai
  const google = (id, sub, extra = {}) => {
    const s = require("crypto").randomBytes(16).toString("hex");
    const n = require("crypto").createHash("sha256").update(s).digest("hex");
    assert.strictEqual(call({ action: "account_google", id, s }).pending, true);
    const idt = JSON.stringify({ aud: context.GOOGLE_CLIENT_ID, iss: "accounts.google.com", nonce: n, sub, exp: Date.now() / 1000 + 60, ...extra });
    const put = call({ action: "google_put", n, idt });
    return put.ok ? call({ action: "account_google", id, s }) : put;
  };
  assert.strictEqual(google(W, "123456789", { aud: "lain" }).error, "ticket");
  assert.strictEqual(google(W, "123456789", { nonce: "f".repeat(64) }).error, "ticket");
  const link = google(H, "123456789");
  assert.deepStrictEqual([link.user, link.fresh], ["riyan.1", false]);
  const second = google(W, "123456789");
  assert.deepStrictEqual([second.id, second.user, second.fresh], [H, "riyan.1", true]);
  const only = google(W, "555555555");
  assert.strictEqual(only.user, "g:555555555");
  assert.strictEqual(call({ action: "account_sync", id: W, data: "{}" }).ok, true);
  assert.strictEqual(call({ action: "account_delete", id: W, user: only.user }).ok, true);
  assert.strictEqual(call({ action: "account_delete", id: H, ...login }).ok, true);
  assert.strictEqual(google("z".repeat(20), "123456789").id, "z".repeat(20));
  assert.strictEqual(call({ action: "account_login", id: W, ...login }).error, "login");
}

console.log("Server OK");

// Server Mabar Catur Master (Google Apps Script). Pasang: lihat server/PANDUAN.md
// Butuh berkas kedua di proyek GAS berisi salinan rules.js (aturan catur dipakai ulang di sini),
// jadi langkah, hasil, dan skor ditentukan server, bukan oleh HP pemain.

var ROOM_TTL = 21600; // detik (6 jam, batas CacheService)
var IDLE_LIMIT = 120000; // ms: lawan yang menghilang selama ini dianggap kalah
var MIN_PLIES = 6; // ponytail: cukup untuk menahan "buat room lalu menyerah"; anti-curang akun ganda butuh login
// [detik per pemain, tambahan per langkah]; sama dengan CLOCKS di godot/lan.gd
var CLOCKS = [[0, 0], [180, 2], [600, 0], [900, 10], [1800, 0]];
var PROMO = { 2: "N", 3: "B", 4: "R", 5: "Q" };

// POST dipakai untuk foto profil yang terlalu panjang bila lewat alamat
function doPost(e) {
  return doGet(e);
}

function doGet(e) {
  return ContentService.createTextOutput(JSON.stringify(handle(e.parameter)))
    .setMimeType(ContentService.MimeType.JSON);
}

function handle(p) {
  var lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    return route(p);
  } catch (err) {
    return { ok: false, error: String(err.message || err) };
  } finally {
    lock.releaseLock();
  }
}

function fail(code) {
  throw new Error(code);
}

function route(p) {
  if (p.action === "google_put") return googlePut(p); // dipanggil halaman google.html, tanpa id pemain
  var id = String(p.id || "");
  if (!/^[A-Za-z0-9-]{16,64}$/.test(id)) fail("id");
  var name = clean(p.name, 16) || "Pemain";
  if (p.action === "top") return { ok: true, top: leaderboard(id) };
  if (p.action === "profile_get") return profileGet(id);
  if (p.action === "google_info") return { ok: true, ready: true };
  if (/^account_/.test(p.action)) return account(p, id);
  if (/^(profile_save|friends|friend_add|friend_accept|friend_remove|view)$/.test(p.action)) return social(p, id, name);
  var pid = /^[A-Z2-9]{8}$/.test(p.code) ? p.code : ""; // ID teman, boleh dilihat lawan
  var character = Math.max(0, Math.min(4, Math.floor(Number(p.char)) || 0));
  var look = [p.theme, p.venue].map(function (v) { return Math.max(0, Math.min(99, Math.floor(Number(v)) || 0)); });
  if (p.action === "create") {
    var tc = Math.max(0, Math.min(CLOCKS.length - 1, Math.floor(Number(p.clock)) || 0));
    return create(id, name, pid, character, look, tc);
  }

  var room = loadRoom(String(p.room || ""));
  if (p.action === "join") return join(room, id, name, pid, character, p.spin === "1");
  if (p.action === "watch") { // penonton: hanya membaca, tapi dicatat supaya pemain tahu siapa
    var at = Date.now();
    room.watch = room.watch || {};
    var seen = room.watch[id];
    if (seen ? at - seen.t > 8000 || seen.c !== pid : Object.keys(room.watch).length < 30) {
      room.watch[id] = { n: name, c: pid, t: at };
      saveRoom(room);
    }
    return view(room, "s");
  }
  var me = room.ids.w === id ? "w" : room.ids.b === id ? "b" : fail("player");
  var now = Date.now();
  if (flagged(room)) { // waktu habis diputuskan sebelum apa pun
    saveRoom(room);
    return view(room, me);
  }

  if (p.action === "chat") {
    room.chat = (room.chat || []).concat({ k: clean(p.k, 12), c: me, e: Math.max(-1, Math.min(5, Math.floor(Number(p.emo)))), t: clean(p.text, 60) }).slice(-20);
    saveRoom(room);
    return view(room, me);
  }

  if (p.action === "leave") {
    if (room.status === "waiting") room.status = "done";
    else if (room.status === "playing") finish(room, other(me), "resign");
  } else if (room.status === "playing") {
    var foe = other(me);
    if (now - room.seen[foe] > IDLE_LIMIT) finish(room, me, "timeout");
    else {
      room.seen[me] = now;
      if (p.action === "move") play(room, me, Number(p.n), Number(p.move));
    }
  } else if (p.action === "move") fail("over");
  saveRoom(room);
  return view(room, me);
}

function clean(text, max) {
  return String(text || "").replace(/[\u0000-\u001f<>]/g, "").trim().slice(0, max);
}

// ---------- profil & teman ----------
// p:<id rahasia> = skor + profil pemain; c:<ID teman> = id rahasianya (tidak pernah dikirim ke pemain lain).
// ponytail: Script Properties muat kira-kira 1.000 pemain; lewat itu pindah ke Spreadsheet.

var MAX_FRIENDS = 30;

function readPlayer(store, id) {
  var player = JSON.parse(store.getProperty("p:" + id) || '{"s":0,"w":0,"d":0,"l":0}');
  player.f = player.f || [];
  player.r = player.r || [];
  return player;
}

function writePlayer(store, id, player) {
  store.setProperty("p:" + id, JSON.stringify(player));
}

function newCode(store) {
  var letters = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  var code;
  do {
    code = "";
    for (var i = 0; i < 8; i++) code += letters.charAt(Math.floor(Math.random() * letters.length));
  } while (store.getProperty("c:" + code));
  return code;
}

function drop(list, code) {
  return list.filter(function (c) { return c !== code; });
}

function befriend(me, them) {
  if (me.f.length >= MAX_FRIENDS || them.f.length >= MAX_FRIENDS) fail("many");
  me.r = drop(me.r, them.c);
  them.r = drop(them.r, me.c);
  me.f = drop(me.f, them.c).concat(them.c);
  them.f = drop(them.f, me.c).concat(me.c);
}

function social(p, id, name) {
  var store = PropertiesService.getScriptProperties();
  var me = readPlayer(store, id);
  if (!me.c) {
    me.c = newCode(store);
    store.setProperty("c:" + me.c, id);
  }
  me.n = name;
  if (p.avatar !== undefined) {
    me.a = Math.max(-1, Math.min(17, Math.floor(Number(p.avatar) || 0)));
    me.g = clean(p.negara, 2);
    me.v = clean(p.provinsi, 40);
    me.k = clean(p.kota, 40);
    me.st = maxStats(me.st, p.stat);
  }
  if (p.foto !== undefined && /^[A-Za-z0-9+\/=]{1,8000}$/.test(p.foto)) {
    try {
      store.setProperty("f:" + me.c, p.foto);
    } catch (err) {
      // ponytail: Script Properties penuh (500 KB); pindah ke Drive bila sudah ratusan foto
    }
  }
  if (/^friend_/.test(p.action)) {
    var code = clean(p.friend, 8).toUpperCase();
    if (code === me.c) fail("self");
    var other = store.getProperty("c:" + code) || fail("nofriend");
    var them = readPlayer(store, other);
    if (p.action === "friend_remove") {
      me.f = drop(me.f, code);
      me.r = drop(me.r, code);
      them.f = drop(them.f, me.c);
      them.r = drop(them.r, me.c);
    } else if (me.r.indexOf(code) >= 0) {
      befriend(me, them); // dia sudah meminta lebih dulu
    } else if (p.action === "friend_add" && me.f.indexOf(code) < 0) {
      them.r = drop(them.r, me.c).concat(me.c).slice(-MAX_FRIENDS);
    }
    writePlayer(store, other, them);
  }
  writePlayer(store, id, me);
  var card = function (code, full) {
    var other = store.getProperty("c:" + code);
    var o = other ? readPlayer(store, other) : fail("nofriend");
    var c = { c: code, n: o.n, a: o.a, g: o.g, v: o.v, k: o.k, s: o.s, w: o.w };
    if (o.a === -1) c.p = store.getProperty("f:" + code);
    if (full) {
      c.d = o.d;
      c.l = o.l;
      c.st = o.st;
    }
    return c;
  };
  if (p.action === "view") {
    var seen = clean(p.friend, 8).toUpperCase();
    var profile = card(seen, true);
    var theirs = readPlayer(store, store.getProperty("c:" + seen));
    return { ok: true, code: me.c, profile: profile, friend: me.f.indexOf(seen) >= 0, pending: theirs.r.indexOf(me.c) >= 0 };
  }
  return { ok: true, code: me.c, friends: me.f.map(function (c) { return card(c); }), requests: me.r.map(function (c) { return card(c); }) };
}

// gabungan dua statistik {kunci: angka}; diambil yang terbesar
function maxStats(a, b) {
  var out = {};
  [a, b].forEach(function (text) {
    var stats;
    try { stats = JSON.parse(text || "{}"); } catch (err) { return; }
    Object.keys(stats || {}).slice(0, 30).forEach(function (k) {
      var n = Math.floor(Number(stats[k]));
      if (n > 0) out[k.slice(0, 20)] = Math.max(out[k.slice(0, 20)] || 0, n);
    });
  });
  return JSON.stringify(out);
}

// ---------- akun: masuk dari perangkat mana pun ----------
// u:<username> = {s: garam, h: hash sandi, id: id rahasia pemain}. Data akun menempel di p:<id>.

var MAX_TRIES = 5, LOCK_SECONDS = 900;

function hashPassword(salt, password) {
  var bytes = salt + "|" + password;
  // ponytail: 200 putaran; Apps Script lambat, penahan utamanya batas percobaan di bawah
  for (var i = 0; i < 200; i++) {
    bytes = Utilities.base64Encode(Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, bytes + salt));
  }
  return bytes;
}

function checkPassword(store, user, password) {
  var cache = CacheService.getScriptCache();
  var tries = Number(cache.get("x:" + user)) || 0;
  if (tries >= MAX_TRIES) fail("wait");
  var saved = store.getProperty("u:" + user);
  var a = saved ? JSON.parse(saved) : null;
  if (!a || hashPassword(a.s, password) !== a.h) {
    cache.put("x:" + user, String(tries + 1), LOCK_SECONDS);
    fail("login");
  }
  cache.put("x:" + user, "0", LOCK_SECONDS);
  return a;
}

// ---------- masuk dengan Google (cara yang sama dengan Momo Games dan Nusapoli) ----------
var GOOGLE_CLIENT_ID = "869262897046-2p1i8s88tgmeec64r79dd0heo50vn7kj.apps.googleusercontent.com";

// Jalankan SEKALI dari editor sebelum kode ini diterbitkan: memberi izin menghubungi Google.
function izinkanGoogle() {
  UrlFetchApp.fetch("https://oauth2.googleapis.com/tokeninfo?id_token=x", { muteHttpExceptions: true });
  Logger.log("Izin aktif.");
}

function sha256(text) {
  return Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, text)
    .map(function (b) { return ("0" + (b & 255).toString(16)).slice(-2); }).join("");
}

// periksa token Google, simpan 5 menit di bawah sidik rahasia milik game
function googlePut(p) {
  if (!/^[0-9a-f]{64}$/.test(p.n || "") || String(p.idt || "").length > 4000) fail("data");
  var cache = CacheService.getScriptCache();
  var minute = "gp_" + Math.floor(Date.now() / 60000);
  var count = Number(cache.get(minute)) || 0;
  if (count >= 60) fail("wait");
  cache.put(minute, String(count + 1), 90);
  var res = UrlFetchApp.fetch("https://oauth2.googleapis.com/tokeninfo?id_token=" + encodeURIComponent(p.idt), { muteHttpExceptions: true });
  var t = res.getResponseCode() === 200 ? JSON.parse(res.getContentText()) : {};
  if (t.aud !== GOOGLE_CLIENT_ID || ["accounts.google.com", "https://accounts.google.com"].indexOf(t.iss) < 0 ||
    t.nonce !== p.n || !/^\d+$/.test(t.sub || "") || Number(t.exp) * 1000 < Date.now()) fail("ticket");
  cache.put("g_" + p.n, t.sub, 300);
  return { ok: true };
}

function account(p, id) {
  var store = PropertiesService.getScriptProperties();
  var user = String(p.user || "").toLowerCase();
  var password = String(p.pass || "");
  var me = readPlayer(store, id);

  if (p.action === "account_google") {
    var secret = String(p.s || "");
    if (!/^[0-9a-f]{32}$/.test(secret)) fail("ticket");
    var cache = CacheService.getScriptCache();
    var slot = "g_" + sha256(secret);
    var google = cache.get(slot);
    if (!google) return { ok: true, pending: true }; // halaman login belum selesai
    cache.put(slot, "", 1); // sekali pakai
    var key = "g:" + google; // ":" tidak boleh di nama pengguna biasa, jadi tidak bisa ditebak lewat sandi
    var linked = store.getProperty("u:" + key);
    if (linked) {
      var other = JSON.parse(linked).id;
      return { ok: true, id: other, user: readPlayer(store, other).u, fresh: other !== id };
    }
    // Google baru: menempel ke akun perangkat ini (sudah punya sandi atau belum)
    store.setProperty("u:" + key, JSON.stringify({ id: id }));
    me.google = key;
    me.u = me.u || key;
    writePlayer(store, id, me);
    return { ok: true, id: id, user: me.u, fresh: false };
  }

  if (p.action === "account_register" || p.action === "account_login") {
    if (!/^[a-z0-9_.]{3,20}$/.test(user)) fail("user");
    if (password.length < 8 || password.length > 64) fail("short");
    if (p.action === "account_login") {
      var found = checkPassword(store, user, password);
      return { ok: true, id: found.id, user: user };
    }
    if (store.getProperty("u:" + user)) fail("taken");
    if (me.u) fail("linked");
    var salt = Utilities.getUuid();
    store.setProperty("u:" + user, JSON.stringify({ s: salt, h: hashPassword(salt, password), id: id }));
    me.u = user;
    writePlayer(store, id, me);
    return { ok: true, id: id, user: user };
  }

  if (p.action === "account_delete") {
    if (!me.u || me.u !== user) fail("login");
    // akun yang hanya Google tidak punya sandi: perangkat yang sedang masuk cukup
    if (user.indexOf("g:") !== 0) checkPassword(store, user, password);
    (me.f.concat(me.r)).forEach(function (code) {
      var other = store.getProperty("c:" + code);
      if (!other) return;
      var them = readPlayer(store, other);
      them.f = drop(them.f, me.c);
      them.r = drop(them.r, me.c);
      writePlayer(store, other, them);
    });
    ["u:" + user, "u:" + me.google, "p:" + id, "c:" + me.c, "f:" + me.c].forEach(function (k) { store.deleteProperty(k); });
    return { ok: true };
  }

  // account_sync: yang lebih baru diubah (t) menang, statistik digabung
  if (p.action !== "account_sync" || !me.u) fail("login");
  var sent;
  try { sent = JSON.parse(String(p.data || "{}").slice(0, 2000)); } catch (err) { fail("data"); }
  var saved = me.acc || { t: 0 };
  var t = Math.floor(Number(sent.t)) || 0;
  var newer = t > saved.t;
  var out = { t: newer ? t : saved.t };
  [["nama", 16], ["negara", 2], ["provinsi", 40], ["kode_provinsi", 10], ["kota", 40]].forEach(function (f) {
    var value = newer && sent[f[0]] !== undefined ? clean(sent[f[0]], f[1]) : saved[f[0]];
    if (value !== undefined) out[f[0]] = value;
  });
  [["avatar", -1, 17], ["theme", 0, 99], ["karakter", 0, 4]].forEach(function (f) {
    var value = newer && sent[f[0]] !== undefined ? Math.max(f[1], Math.min(f[2], Math.floor(Number(sent[f[0]])) || 0)) : saved[f[0]];
    if (value !== undefined) out[f[0]] = value;
  });
  out.stat = JSON.parse(maxStats(maxStats(JSON.stringify(saved.stat || {}), me.st), JSON.stringify(sent.stat || {})));
  me.acc = out;
  me.st = JSON.stringify(out.stat);
  if (out.nama) me.n = out.nama;
  writePlayer(store, id, me);
  var reply = { ok: true, data: out, code: me.c || "" };
  if (out.avatar === -1 && me.c) reply.foto = store.getProperty("f:" + me.c) || "";
  return reply;
}

function profileGet(id) {
  var store = PropertiesService.getScriptProperties();
  var me = store.getProperty("p:" + id) ? readPlayer(store, id) : null;
  return { ok: true, profile: me && { n: me.n, a: me.a, g: me.g, v: me.v, k: me.k, st: me.st } };
}

function create(id, name, pid, character, look, tc) {
  var cache = CacheService.getScriptCache();
  var code;
  do code = String(10000 + Math.floor(Math.random() * 90000));
  while (cache.get("r:" + code));
  var room = { code: code, status: "waiting", ids: { w: id }, names: { w: name }, codes: { w: pid }, chars: { w: character }, look: look, tc: tc, seen: {}, moves: [], result: null, winner: null };
  saveRoom(room);
  return view(room, "w");
}

function join(room, id, name, pid, character, spin) {
  if (room.ids.b === id) return view(room, "b");
  if (room.status !== "waiting" && room.ids.w === id) return view(room, "w"); // sudah duduk, warnanya hasil undian
  if (room.status !== "waiting" || room.ids.w === id) fail("full");
  room.ids.b = id;
  room.names.b = name;
  room.codes = room.codes || {};
  room.codes.b = pid;
  room.chars = room.chars || { w: 0 };
  room.chars.b = character === room.chars.w ? (character + 1) % 5 : character; // tidak boleh sama
  var mine = "b";
  if (spin) { // undi siapa yang putih
    room.spin = true;
    if (Math.random() < 0.5) {
      ["ids", "names", "codes", "chars"].forEach(function (key) {
        var swap = room[key].w;
        room[key].w = room[key].b;
        room[key].b = swap;
      });
      mine = "w";
    }
  }
  room.status = "playing";
  room.time = { w: CLOCKS[room.tc || 0][0] * 1000, b: CLOCKS[room.tc || 0][0] * 1000 };
  room.seen = { w: Date.now(), b: Date.now() };
  saveRoom(room);
  return view(room, mine);
}

function loadRoom(code) {
  var text = /^\d{5}$/.test(code) && CacheService.getScriptCache().get("r:" + code);
  return text ? JSON.parse(text) : fail("room");
}

function saveRoom(room) {
  CacheService.getScriptCache().put("r:" + room.code, JSON.stringify(room), ROOM_TTL);
}

// sisa waktu dalam milidetik; jam berjalan sesudah langkah pertama
function timeLeft(room, color) {
  if (!room.time) return CLOCKS[room.tc || 0][0] * 1000;
  var running = room.status === "playing" && room.moves.length > 0 && color === (room.moves.length % 2 ? "b" : "w");
  return Math.max(0, room.time[color] - (running ? Date.now() - room.turnAt : 0));
}

function flagged(room) {
  var turn = room.moves.length % 2 ? "b" : "w";
  if (!room.tc || room.status !== "playing" || !room.moves.length || timeLeft(room, turn) > 0) return false;
  room.time[turn] = 0;
  var winner = other(turn);
  var state = newState();
  room.moves.forEach(function (m) {
    var d = decode(m);
    state = applyMove(state, d.from, d.to, PROMO[d.promo] || "Q");
  });
  var pieces = 0; // lawan yang tinggal raja tidak bisa menang karena waktu
  state.board.forEach(function (row) {
    row.forEach(function (piece) { if (piece && piece[0] === winner) pieces++; });
  });
  if (pieces === 1) finish(room, null, "flagdraw");
  else finish(room, winner, "flag");
  return true;
}

function view(room, me) {
  var watchers = Object.keys(room.watch || {}).map(function (k) { return room.watch[k]; })
    .filter(function (w) { return Date.now() - w.t < 20000; })
    .map(function (w) { return { n: w.n, c: w.c }; }); // id rahasia tidak ikut
  return {
    watchers: watchers,
    tc: room.tc || 0,
    clock: [timeLeft(room, "w"), timeLeft(room, "b")],
    theme: (room.look || [0, 0])[0],
    venue: (room.look || [0, 0])[1],
    ok: true, room: room.code, color: me, status: room.status, moves: room.moves,
    white: room.names.w, black: room.names.b || null, result: room.result, winner: room.winner,
    chat: room.chat || [], wk: (room.chars || {}).w || 0, bk: (room.chars || {}).b, spin: !!room.spin, wc: (room.codes || {}).w || "", bc: (room.codes || {}).b || "",
  };
}

// langkah dikirim sebagai angka: asal | tujuan<<6 | promosi<<12 (petak = baris*8 + kolom)
function decode(m) {
  return { from: { row: (m & 63) >> 3, col: m & 7 }, to: { row: ((m >> 6) & 63) >> 3, col: (m >> 6) & 7 }, promo: m >> 12 };
}

function play(room, me, n, code) {
  if (n !== room.moves.length) fail("sync");
  var state = newState();
  var seen = {};
  seen[positionKey(state)] = 1;
  room.moves.forEach(function (m) {
    var d = decode(m);
    state = applyMove(state, d.from, d.to, PROMO[d.promo] || "Q");
    var key = positionKey(state);
    seen[key] = (seen[key] || 0) + 1;
  });
  if (state.turn !== me) fail("turn");
  if (!(code >= 0 && code < 6 << 12 && Math.floor(code) === code)) fail("illegal");
  var d = decode(code);
  var piece = state.board[d.from.row][d.from.col];
  if (!piece || piece[0] !== me) fail("illegal");
  var legal = legalMoves(state, d.from.row, d.from.col).some(function (t) {
    return t.row === d.to.row && t.col === d.to.col;
  });
  var promotes = piece[1] === "P" && (d.to.row === 0 || d.to.row === 7);
  if (!legal || promotes !== Boolean(PROMO[d.promo]) || (!promotes && d.promo !== 0)) fail("illegal");

  state = applyMove(state, d.from, d.to, PROMO[d.promo] || "Q");
  if (room.tc) {
    if (room.moves.length) room.time[me] = timeLeft(room, me) + CLOCKS[room.tc][1] * 1000;
    room.turnAt = Date.now();
  }
  room.moves.push(code);
  var key = positionKey(state);
  var result = gameResult(state) || (seen[key] >= 2 ? "repetition" : null);
  if (result) finish(room, result === "checkmate" ? me : null, result);
}

function finish(room, winner, result) {
  room.status = "done";
  room.winner = winner;
  room.result = result;
  if (room.moves.length < MIN_PLIES) return;
  ["w", "b"].forEach(function (color) {
    addScore(room.ids[color], room.names[color], !winner ? "d" : winner === color ? "w" : "l");
  });
}

function addScore(id, name, outcome) {
  var store = PropertiesService.getScriptProperties();
  var player = JSON.parse(store.getProperty("p:" + id) || '{"s":0,"w":0,"d":0,"l":0}');
  player.n = name;
  player[outcome]++;
  player.s += { w: 30, d: 10, l: 2 }[outcome];
  store.setProperty("p:" + id, JSON.stringify(player));
}

// ponytail: membaca semua pemain tiap kali; pindah ke Spreadsheet kalau sudah ribuan
function leaderboard(id) {
  var all = PropertiesService.getScriptProperties().getProperties();
  var list = Object.keys(all)
    .filter(function (k) { return k.indexOf("p:") === 0; })
    .map(function (k) {
      var p = JSON.parse(all[k]);
      return { n: p.n, c: p.c, s: p.s, w: p.w, d: p.d, l: p.l, me: k === "p:" + id };
    })
    .filter(function (p) { return p.w + p.d + p.l > 0; }) // yang baru punya profil belum masuk papan
    .sort(function (a, b) { return b.s - a.s || b.w - a.w; });
  return list.map(function (p, i) { p.rank = i + 1; return p; })
    .filter(function (p) { return p.rank <= 20 || p.me; });
}

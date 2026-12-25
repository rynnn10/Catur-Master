// Pusat "Masuk dengan Google" untuk semua game. Lihat PANDUAN.md.
// Script Properties: CLIENT_ID dan CLIENT_SECRET (OAuth client jenis Web application).
// Berkas lain di proyek: rahasia.js (LOGIN_SECRET, sama dengan yang di server game) dan alamat.js (LOGIN_URL).
//
// Alur: game membuka ?start=<acak 32 hex> -> pemain memilih akun Google -> halaman menampilkan kode 6 angka
// -> pemain mengetik kode di game -> game menukar (start, kode) menjadi tiket bertanda tangan.
// Kode yang harus diketik itu penting: orang yang mengirim tautan ke korban tidak ikut mendapat akunnya.

var TTL = 600, MAX_TRIES = 5;

// jalankan sekali dari editor lalu klik Izinkan
function izinkan() {
  UrlFetchApp.fetch("https://oauth2.googleapis.com/token", { muteHttpExceptions: true });
  Logger.log("Redirect URI: " + LOGIN_URL);
}

function doGet(e) {
  return route(e.parameter);
}

function doPost(e) {
  return route(e.parameter);
}

function route(p) {
  if (p.ready !== undefined) return json({ ok: true, ready: !!setting("CLIENT_ID") && !!setting("CLIENT_SECRET") });
  if (p.claim !== undefined) return json(claim(String(p.claim), String(p.kode || "")));
  if (p.code !== undefined) return callback(String(p.code), String(p.state || ""));
  if (p.start !== undefined) return start(String(p.start));
  return page("<p>Login Google untuk game.</p>");
}

function setting(name) {
  return PropertiesService.getScriptProperties().getProperty(name);
}

function json(value) {
  return ContentService.createTextOutput(JSON.stringify(value)).setMimeType(ContentService.MimeType.JSON);
}

function page(body) {
  return HtmlService.createHtmlOutput('<meta charset="utf-8"><style>body{font:18px/1.6 sans-serif;text-align:center;padding:2rem}' +
    'a.b{display:inline-block;padding:14px 22px;border-radius:12px;background:#1a73e8;color:#fff;text-decoration:none}' +
    '.k{font-size:44px;letter-spacing:8px;font-weight:bold}</style>' + body)
    .setTitle("Masuk dengan Google").addMetaTag("viewport", "width=device-width, initial-scale=1");
}

function validState(state) {
  return /^[a-f0-9]{32}$/.test(state);
}

function start(state) {
  if (!validState(state)) return page("<p>Tautan tidak sah.</p>");
  if (!setting("CLIENT_ID")) return page("<p>Login Google belum disiapkan.</p>");
  var url = "https://accounts.google.com/o/oauth2/v2/auth?response_type=code&scope=openid&prompt=select_account" +
    "&client_id=" + encodeURIComponent(setting("CLIENT_ID")) + "&redirect_uri=" + encodeURIComponent(LOGIN_URL) + "&state=" + state;
  return page('<p>Pilih akun Google untuk menyimpan data permainanmu.</p><p><a class="b" target="_top" href="' + url + '">Lanjutkan dengan Google</a></p>');
}

function callback(code, state) {
  if (!validState(state)) return page("<p>Tautan tidak sah.</p>");
  var reply = UrlFetchApp.fetch("https://oauth2.googleapis.com/token", {
    method: "post",
    muteHttpExceptions: true,
    payload: { code: code, client_id: setting("CLIENT_ID"), client_secret: setting("CLIENT_SECRET"), redirect_uri: LOGIN_URL, grant_type: "authorization_code" },
  });
  if (reply.getResponseCode() !== 200) return page("<p>Google menolak. Ulangi dari game.</p>");
  // id_token diterima langsung dari Google lewat HTTPS, jadi cukup dibaca dan dicocokkan tujuannya
  var part = JSON.parse(reply.getContentText()).id_token.split(".")[1];
  while (part.length % 4) part += "=";
  var token = JSON.parse(Utilities.newBlob(Utilities.base64DecodeWebSafe(part)).getDataAsString());
  if (token.aud !== setting("CLIENT_ID") || !token.sub) return page("<p>Login tidak sah.</p>");
  var kode = String(parseInt(Utilities.getUuid().replace(/-/g, "").slice(0, 8), 16) % 1000000 + 1000000).slice(1);
  CacheService.getScriptCache().put("s:" + state, JSON.stringify({ sub: token.sub, kode: kode, tries: 0 }), TTL);
  return page('<p>Ketik kode ini di game:</p><p class="k">' + kode + "</p><p>Jangan berikan kode ini kepada siapa pun.</p>");
}

function claim(state, kode) {
  var lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    var cache = CacheService.getScriptCache();
    var saved = validState(state) && JSON.parse(cache.get("s:" + state) || "null");
    if (!saved) return { ok: false, error: "expired" };
    if (saved.kode !== kode) {
      saved.tries++;
      if (saved.tries >= MAX_TRIES) cache.remove("s:" + state);
      else cache.put("s:" + state, JSON.stringify(saved), TTL);
      return { ok: false, error: "kode" };
    }
    cache.remove("s:" + state); // sekali pakai
    var body = saved.sub + "." + (Math.floor(Date.now() / 1000) + 300);
    return { ok: true, ticket: body + "." + Utilities.base64EncodeWebSafe(Utilities.computeHmacSha256Signature(body, LOGIN_SECRET)) };
  } finally {
    lock.releaseLock();
  }
}

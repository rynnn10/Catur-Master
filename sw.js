// Network-first: update langsung terpakai saat online, cache dipakai saat offline.
const CACHE = "catur-v3";
const FILES = [
  "./", "index.html", "style.css", "rules.js", "sfx.js", "script.js", "manifest.webmanifest",
  "assets/icon-192.png", "assets/icon-512.png",
  "assets/bg1.png", "assets/bg2.png", "assets/bg3.png", "assets/bg4.png", "assets/bg5.png",
  "backsound.mp3", "gmmulai.mp3", "kalah.mp3", "menang.wav", "seri.mp3", "skak.mp3", "skakmat.mp3",
  "https://cdn.jsdelivr.net/npm/html2canvas@1.4.1/dist/html2canvas.min.js",
];

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(FILES)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (e) => e.waitUntil(clients.claim()));

self.addEventListener("fetch", (e) => {
  if (e.request.method !== "GET") return;
  e.respondWith(
    fetch(e.request)
      .then((res) => {
        if (res.status === 200) {
          const copy = res.clone();
          caches.open(CACHE).then((c) => c.put(e.request, copy));
        }
        return res;
      })
      .catch(async () => (await caches.match(e.request)) || Response.error())
  );
});

// Server lokal untuk memasang game sebagai aplikasi. Jalankan: node server.js
const http = require("http");
const fs = require("fs");
const path = require("path");
const PORT = 5178;
const TYPES = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".css": "text/css",
  ".webmanifest": "application/manifest+json", ".png": "image/png",
  ".mp3": "audio/mpeg", ".wav": "audio/wav",
};

http
  .createServer((req, res) => {
    let name;
    try {
      name = decodeURIComponent(new URL(req.url, "http://x").pathname);
    } catch {
      return res.writeHead(400).end();
    }
    const file = path.join(__dirname, name === "/" ? "index.html" : name);
    const type = TYPES[path.extname(file)];
    if (!file.startsWith(__dirname + path.sep) || !type) return res.writeHead(404).end();
    fs.readFile(file, (err, data) => {
      if (err) return res.writeHead(404).end();
      res.writeHead(200, { "Content-Type": type }).end(data);
    });
  })
  .listen(PORT, "127.0.0.1", () => console.log(`Catur Master: http://localhost:${PORT}`));

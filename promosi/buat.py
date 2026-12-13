"""Buat kode QR unduhan dan video promosi (butuh Godot, ffmpeg, dan opencv-python).

    python promosi/buat.py
"""
import os
import subprocess

import cv2
import numpy as np

# rilis terbaru selalu memuat berkas bernama tetap ini (lihat rilis.ps1)
URL = "https://github.com/rynnn10/Catur-Master/releases/latest/download/CaturMaster.apk"
HERE = os.path.dirname(os.path.abspath(__file__))
GODOT = os.path.expanduser("~/Godot472/bin/Godot_v4.7.2-stable_win64_console.exe")
W, H = 720, 1560

qr = cv2.QRCodeEncoder_create().encode(URL)
qr = cv2.copyMakeBorder(qr, 3, 3, 3, 3, cv2.BORDER_CONSTANT, value=255)
qr = cv2.resize(qr, (560, 560), interpolation=cv2.INTER_NEAREST)
assert cv2.QRCodeDetector().detectAndDecode(qr)[0] == URL, "kode QR tidak terbaca"
cv2.imwrite(os.path.join(HERE, "qr-unduh.png"), qr)

card = np.full((H, W, 3), (56, 16, 27), np.uint8)
card[(H - 560) // 2:(H + 560) // 2, (W - 560) // 2:(W + 560) // 2] = cv2.cvtColor(qr, cv2.COLOR_GRAY2BGR)
card_file = os.path.join(HERE, "kartu.png")
cv2.imwrite(card_file, card)

raw = os.path.join(HERE, "rekaman.avi")
out = os.path.join(HERE, "CaturMaster-promo.mp4")
project = os.path.join(HERE, "..", "godot")
subprocess.run([GODOT, "--path", project, "--resolution", "412x892", "--write-movie", raw,
                "--fixed-fps", "30", "res://alat/promo.tscn"], check=True)
fit = f"scale={W}:{H}:force_original_aspect_ratio=decrease:flags=lanczos,pad={W}:{H}:-1:-1,setsar=1,fps=30,format=yuv420p"
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-loop", "1", "-t", "4", "-i", card_file,
                "-f", "lavfi", "-t", "4", "-i", "anullsrc=r=44100:cl=stereo",
                "-filter_complex", f"[0:v]{fit}[v0];[1:v]{fit}[v1];[0:a]aresample=44100[a0];[v0][a0][v1][2:a]concat=n=2:v=1:a=1[v][a]",
                "-map", "[v]", "-map", "[a]", "-c:v", "libx264", "-crf", "24", "-preset", "slow",
                "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", out], check=True)
os.remove(raw)
os.remove(card_file)
print(out, round(os.path.getsize(out) / 1e6, 1), "MB")

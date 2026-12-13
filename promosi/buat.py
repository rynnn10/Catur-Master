"""Buat video promosi dan poster unduh berisi pratinjau game (butuh Godot, ffmpeg, opencv-python, pillow).

    python promosi/buat.py
"""
import os
import subprocess

import cv2
from PIL import Image, ImageDraw, ImageFilter, ImageFont

# rilis terbaru selalu memuat berkas bernama tetap ini (lihat rilis.ps1)
URL = "https://github.com/rynnn10/Catur-Master/releases/latest/download/CaturMaster.apk"
HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.join(HERE, "..", "godot")
GODOT = os.path.expanduser("~/Godot472/bin/Godot_v4.7.2-stable_win64_console.exe")
W, H = 720, 1560
GOLD, DARK = (255, 214, 122), (27, 16, 56)
SHOTS = [9.6, 18.8, 7.2]  # detik rekaman untuk pratinjau poster: kiri, tengah, kanan

raw = os.path.join(HERE, "rekaman.avi")
video = os.path.join(HERE, "CaturMaster-promo.mp4")
poster_file = os.path.join(HERE, "poster-unduh.png")
subprocess.run([GODOT, "--path", PROJECT, "--resolution", "412x892", "--write-movie", raw,
                "--fixed-fps", "30", "res://alat/promo.tscn"], check=True)


def frame(second):
    capture = cv2.VideoCapture(raw)
    capture.set(cv2.CAP_PROP_POS_FRAMES, int(second * 30))
    ok, image = capture.read()
    capture.release()
    assert ok, f"tidak ada bingkai di detik {second}"
    return Image.fromarray(cv2.cvtColor(image, cv2.COLOR_BGR2RGB))


def rounded(image, radius):
    mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, image.width - 1, image.height - 1), radius, fill=255)
    out = image.convert("RGBA")
    out.putalpha(mask)
    return out


def phone(image, width, angle):
    screen = image.resize((width, width * image.height // image.width), Image.LANCZOS)
    body = Image.new("RGBA", (screen.width + 14, screen.height + 14), (0, 0, 0, 0))
    ImageDraw.Draw(body).rounded_rectangle((0, 0, body.width - 1, body.height - 1), 30, fill=(12, 8, 26), outline=GOLD, width=3)
    body.alpha_composite(rounded(screen, 24), (7, 7))
    return body.rotate(angle, Image.BICUBIC, expand=True)


def place(canvas, item, center):
    at = (center[0] - item.width // 2, center[1] - item.height // 2)
    shadow = Image.new("RGBA", item.size, (0, 0, 0, 150))
    shadow.putalpha(item.getchannel("A").point(lambda a: a * 150 // 255))
    pad = Image.new("RGBA", (item.width + 80, item.height + 80), (0, 0, 0, 0))
    pad.alpha_composite(shadow, (40, 52))
    canvas.alpha_composite(pad.filter(ImageFilter.GaussianBlur(16)), (at[0] - 40, at[1] - 40))
    canvas.alpha_composite(item, at)


def text(draw, y, words, size, color):
    font = ImageFont.truetype("C:/Windows/Fonts/seguibl.ttf", size)
    draw.text((W // 2, y), words, font=font, fill=color, anchor="mm", stroke_width=max(2, size // 18), stroke_fill=DARK)


# kode QR tingkat koreksi tinggi supaya boleh ditempeli ikon di tengah
params = cv2.QRCodeEncoder_Params()
params.correction_level = cv2.QRCodeEncoder_CORRECT_LEVEL_H
code = cv2.QRCodeEncoder_create(params).encode(URL)
size = 500
qr = Image.fromarray(code).resize((size, size), Image.NEAREST).convert("RGB")
qr = Image.composite(Image.new("RGB", qr.size, "white"), Image.new("RGB", qr.size, DARK), qr.convert("L"))
icon = Image.open(os.path.join(PROJECT, "icon.png")).convert("RGBA").resize((104, 104), Image.LANCZOS)
badge = Image.new("RGB", (120, 120), "white")
badge.paste(rounded(icon, 24), (8, 8), rounded(icon, 24))
qr.paste(badge, ((size - 120) // 2, (size - 120) // 2))

# latar gradasi ungu dengan motif papan samar
poster = Image.new("RGBA", (W, H))
draw = ImageDraw.Draw(poster)
for y in range(H):
    t = y / H
    draw.line([(0, y), (W, y)], fill=(int(92 - 68 * t), int(45 - 31 * t), int(145 - 97 * t), 255))
board = Image.new("RGBA", (W, H), (0, 0, 0, 0))
for x in range(12):
    for y in range(26):
        if (x + y) % 2:
            ImageDraw.Draw(board).rectangle((x * 64 - 24, y * 64, x * 64 + 40, y * 64 + 64), fill=(255, 255, 255, 10))
poster.alpha_composite(board)

draw = ImageDraw.Draw(poster)
text(draw, 92, "CATUR MASTER", 74, GOLD)
left, middle, right = (frame(s) for s in SHOTS)
place(poster, phone(left, 250, 9), (138, 540))
place(poster, phone(right, 250, -9), (W - 138, 540))
place(poster, phone(middle, 320, 0), (W // 2, 520))

card = Image.new("RGBA", (size + 48, size + 48), (0, 0, 0, 0))
ImageDraw.Draw(card).rounded_rectangle((0, 0, card.width - 1, card.height - 1), 44, fill="white", outline=GOLD, width=8)
card.paste(qr, (24, 24))
place(poster, card, (W // 2, 1170))
text(ImageDraw.Draw(poster), 1494, "Pindai untuk unduh", 40, (255, 255, 255))

poster.convert("RGB").save(poster_file)
read = cv2.QRCodeDetector().detectAndDecode(cv2.imread(poster_file))[0]
assert read == URL, f"kode QR di poster tidak terbaca: {read!r}"

# video: rekaman lalu poster memudar masuk
length = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", raw],
                              capture_output=True, text=True, check=True).stdout)
fit = f"scale={W}:{H}:force_original_aspect_ratio=decrease:flags=lanczos,pad={W}:{H}:-1:-1,setsar=1,fps=30,format=yuv420p,settb=AVTB"
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-loop", "1", "-t", "6", "-i", poster_file,
                "-f", "lavfi", "-t", "6", "-i", "anullsrc=r=44100:cl=stereo",
                "-filter_complex", f"[0:v]{fit}[v0];[1:v]{fit}[v1];[0:a]aresample=44100[a0];"
                f"[v0][v1]xfade=transition=fade:duration=0.8:offset={length - 0.8}[v];[a0][2:a]acrossfade=d=0.8[a]",
                "-map", "[v]", "-map", "[a]", "-c:v", "libx264", "-crf", "24", "-preset", "slow",
                "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", video], check=True)
os.remove(raw)
print(video, round(os.path.getsize(video) / 1e6, 1), "MB,", round(length + 5.2), "detik")

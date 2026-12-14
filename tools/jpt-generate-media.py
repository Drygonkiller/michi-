"""Generate only Michi-authored vector illustrations and Japanese speech.

Tool dependencies are installed outside the project and are never hosted/bundled.
Usage: python tools/jpt-generate-media.py --packages /path/to/python-packages
"""
from __future__ import annotations
import argparse
import hashlib
import importlib.metadata
import json
import math
from pathlib import Path
import sys

parser = argparse.ArgumentParser()
parser.add_argument("--packages", required=True)
args = parser.parse_args()
packages = Path(args.packages).resolve()
sys.path.insert(0, str(packages))
import numpy as np
import lameenc
import pyopenjtalk
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "hosting" / "jpt-media" / "original"
OUT.mkdir(parents=True, exist_ok=True)
FONT = ROOT / "assets" / "fonts" / "NotoSansJP.ttf"
FONT_EN = ROOT / "assets" / "fonts" / "DMSans.ttf"
INK = "#20372F"
SAGE = "#DDE8C1"
BACKGROUND = "#FAF8F0"


def draw_scene(scene: str) -> Image.Image:
    image = Image.new("RGB", (960, 640), BACKGROUND)
    draw = ImageDraw.Draw(image)
    jp = lambda size: ImageFont.truetype(str(FONT), size)
    en = lambda size: ImageFont.truetype(str(FONT_EN), size)
    draw.rounded_rectangle((18, 18, 942, 622), 34, fill="white", outline="#D7E0D4", width=3)
    if scene == "apples":
        draw.text((480, 62), "いろと かず", font=jp(38), fill=INK, anchor="mm")
        for (x, y), color in zip([(300, 250), (660, 250), (300, 465), (660, 465)], ["#E6534E", "#E6534E", "#E6534E", "#78B269"]):
            draw.ellipse((x-82, y-58, x+82, y+78), fill=color, outline=INK, width=4)
            draw.line((x, y-50, x+12, y-96), fill="#77533E", width=12)
            draw.ellipse((x+8, y-98, x+70, y-65), fill="#76A674", outline=INK, width=2)
            draw.arc((x-54, y-33, x-10, y+32), 140, 240, fill="#FFCEC6", width=9)
    elif scene == "clock":
        cx, cy, radius = 480, 345, 238
        draw.text((480, 62), "いま なんじ？", font=jp(38), fill=INK, anchor="mm")
        draw.ellipse((cx-radius, cy-radius, cx+radius, cy+radius), fill="#F4F7EA", outline=INK, width=9)
        for n in range(1, 13):
            angle = math.radians(n * 30 - 90)
            draw.text((cx+math.cos(angle)*192, cy+math.sin(angle)*192), str(n), font=en(35), fill=INK, anchor="mm")
        # 7:30: minute hand at 6; hour hand halfway between 7 and 8.
        for deg, length, width, color in [(180, 164, 10, "#D95743"), (225, 113, 17, INK)]:
            angle = math.radians(deg-90)
            draw.line((cx, cy, cx+math.cos(angle)*length, cy+math.sin(angle)*length), fill=color, width=width)
        draw.ellipse((cx-14, cy-14, cx+14, cy+14), fill=INK)
    elif scene == "desk":
        draw.text((480, 63), "へやの なか", font=jp(38), fill=INK, anchor="mm")
        draw.rounded_rectangle((115, 180, 745, 245), 12, fill="#DDB68A", outline=INK, width=5)
        draw.rectangle((145, 243, 180, 560), fill="#A88162", outline=INK, width=4)
        draw.rectangle((680, 243, 715, 560), fill="#A88162", outline=INK, width=4)
        draw.rounded_rectangle((300, 141, 510, 177), 5, fill="#77A6CD", outline=INK, width=3)
        draw.ellipse((365, 320, 575, 465), outline="#A63336", width=20)
        draw.rounded_rectangle((325, 385, 620, 570), 23, fill="#DD5756", outline=INK, width=5)
        draw.rounded_rectangle((368, 438, 578, 537), 10, fill="#F68A7B", outline=INK, width=3)
    elif scene == "bus":
        draw.text((480, 67), "バスの じこく", font=jp(39), fill=INK, anchor="mm")
        for y, label, time in [(200, "出発", "08:15"), (405, "到着", "09:05")]:
            draw.rounded_rectangle((125, y-65, 835, y+65), 18, fill=SAGE, outline=INK, width=3)
            draw.text((230, y), label, font=jp(38), fill=INK, anchor="mm")
            draw.text((575, y), time, font=en(76), fill=INK, anchor="mm")
        draw.line((480, 282, 480, 320), fill=INK, width=7)
        draw.polygon([(465, 309), (495, 309), (480, 330)], fill=INK)
    elif scene == "shop":
        draw.text((480, 66), "みちショップ", font=jp(42), fill=INK, anchor="mm")
        draw.text((480, 143), "10:00 – 18:00", font=en(58), fill=INK, anchor="mm")
        draw.rounded_rectangle((100, 210, 860, 300), 16, fill="#FFE7DE", outline=INK, width=3)
        draw.text((480, 255), "火曜日は お休み", font=jp(42), fill="#A82F31", anchor="mm")
        for i, day in enumerate(["月", "火", "水", "木", "金", "土", "日"]):
            x = 109 + i * 108
            draw.rounded_rectangle((x, 357, x+94, 520), 14, fill="#F5C7C0" if i == 1 else "#E4EDD1", outline=INK, width=2)
            draw.text((x+47, 397), day, font=jp(36), fill=INK, anchor="mm")
            draw.text((x+47, 468), "休" if i == 1 else "○", font=jp(37), fill=INK, anchor="mm")
    elif scene == "train":
        draw.text((480, 65), "電車の じかん", font=jp(40), fill=INK, anchor="mm")
        xs = [180, 480, 780]
        draw.line((180, 295, 780, 295), fill="#809B72", width=14)
        for x, label in zip(xs, ["A", "B", "C"]):
            draw.ellipse((x-50, 245, x+50, 345), fill=SAGE, outline=INK, width=5)
            draw.text((x, 294), label, font=en(52), fill=INK, anchor="mm")
        draw.text((330, 220), "10分", font=jp(35), fill=INK, anchor="mm")
        draw.text((630, 220), "8分", font=jp(35), fill=INK, anchor="mm")
        draw.text((180, 420), "14:00 発", font=jp(31), fill=INK, anchor="mm")
        draw.text((480, 420), "6分 待つ", font=jp(31), fill=INK, anchor="mm")
        draw.text((780, 420), "？ 到着", font=jp(31), fill=INK, anchor="mm")
    else:
        raise ValueError(f"Unknown original scene: {scene}")
    image = image.resize((720, 480), Image.Resampling.LANCZOS)
    return image.quantize(colors=96, method=Image.Quantize.MEDIANCUT)


scripts = json.loads((ROOT / "firebase" / "jpt" / "media-scripts.original.json").read_text(encoding="utf-8-sig"))["items"]
manifest = []
for item in scripts:
    level, ident = item["level"], item["id"]
    image_file = OUT / "jpt" / level / "images" / f"{ident}.png"
    audio_file = OUT / "jpt" / level / "audio" / f"{ident}.mp3"
    image_file.parent.mkdir(parents=True, exist_ok=True)
    audio_file.parent.mkdir(parents=True, exist_ok=True)
    draw_scene(item["scene"]).save(image_file, optimize=True)
    waveform, rate = pyopenjtalk.tts(item["text"], speed=0.88)
    waveform = waveform.astype(np.float64)
    peak = max(1.0, float(np.max(np.abs(waveform))))
    pcm = np.clip(waveform / peak * 28000, -32768, 32767).astype("<i2")
    encoder = lameenc.Encoder()
    encoder.set_bit_rate(48)
    encoder.set_in_sample_rate(rate)
    encoder.set_out_sample_rate(24000)
    encoder.set_channels(1)
    encoder.set_quality(2)
    encoder.silence()
    mp3 = encoder.encode(pcm.tobytes()) + encoder.flush()
    audio_file.write_bytes(mp3)
    for file, kind in [(image_file, "image"), (audio_file, "audio")]:
        manifest.append({"questionId": ident, "level": level, "releaseStage": item["releaseStage"], "kind": kind, "path": "/" + file.relative_to(OUT).as_posix(), "bytes": file.stat().st_size, "sha256": hashlib.sha256(file.read_bytes()).hexdigest(), **({"durationSeconds": round(len(pcm)/rate, 3), "sampleRate": 24000, "channels": 1, "bitrateKbps": 48, "voice": "Mei normal / Open JTalk", "originalScript": item["text"]} if kind == "audio" else {"width": 720, "height": 480})})
    print(json.dumps({"questionId": ident, "audioSeconds": round(len(pcm)/rate, 2), "audioBytes": len(mp3), "imageBytes": image_file.stat().st_size}, ensure_ascii=True))

host_root = ROOT / "hosting" / "jpt-media"
voice_license = (packages / "pyopenjtalk" / "htsvoice" / "LICENSE_mei_normal.htsvoice").read_text(encoding="utf-8")
dictionary_license = (packages / "pyopenjtalk" / "dictionary" / "COPYING").read_text(encoding="utf-8", errors="replace")
software_license = (packages / "pyopenjtalk_plus-0.4.1.post10.dist-info" / "licenses" / "LICENSE.md").read_text(encoding="utf-8")
credits = """Michi original JPT practice media — credits

Question wording, illustrations and speech scripts: original Michi practice content,
authored 11 December 2026. These are independent exercises, not official JPT/YBM
questions. No YBM source text, photographs, answer options or audio was used.

Japanese synthetic speech: HTS Voice "Mei" (normal), MMDAgent Project Team,
Copyright (c) 2009–2013 Nagoya Institute of Technology, Department of Computer Science.
Voice licence: Creative Commons Attribution 3.0 (CC BY 3.0).
https://creativecommons.org/licenses/by/3.0/
https://github.com/tsukumijima/pyopenjtalk-plus/blob/master/pyopenjtalk/htsvoice/LICENSE_mei_normal.htsvoice
Changes: Michi-authored sentences were synthesized locally at speed 0.88,
normalized and encoded as mono 24 kHz / 48 kbps MP3. No endorsement is implied.

Local generation software (not hosted or bundled with the app):
pyopenjtalk-plus 0.4.1.post10 (MIT), Open JTalk/HTS engine (BSD-style),
Open JTalk dictionary (NAIST/UniDic/BSD-style terms below),
lameenc 1.9.0 (LGPL-3.0-or-later), Pillow 13.0.0 (MIT-CMU), NumPy 2.5.5 (BSD),
Pydantic (MIT), SudachiPy/Sudachi dictionary (Apache-2.0), and their Python helpers.
Only the generated speech and original raster illustrations are distributed here;
no model, dictionary, synthesizer, encoder, Python package or executable is served.
Project/package pages: https://pypi.org/project/pyopenjtalk-plus/
https://pypi.org/project/lameenc/ https://pypi.org/project/Pillow/

Illustration text uses the app's Noto Sans JP font (SIL Open Font License 1.1).
The generated images contain rendered text, not an embedded font.
https://fonts.google.com/noto/specimen/Noto+Sans+JP/about

FULL UPSTREAM MEI VOICE NOTICE
""" + voice_license + "\nLOCAL GENERATION DICTIONARY NOTICES\n" + dictionary_license + "\nPYOPENJTALK SOFTWARE NOTICE\n" + software_license
(host_root / "ATTRIBUTION.txt").write_text(credits, encoding="utf-8")
(ROOT / "firebase" / "jpt" / "media.original.manifest.json").write_text(json.dumps({"mediaBaseUrl": "https://michi-jpt-media-20261013.web.app", "totalBytes": sum(f["bytes"] for f in manifest), "files": manifest}, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
print(json.dumps({"mediaFiles": len(manifest), "totalBytes": sum(f["bytes"] for f in manifest)}))

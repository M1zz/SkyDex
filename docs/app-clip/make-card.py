# -*- coding: utf-8 -*-
"""앱 클립 카드 그림 1800x1200 — 앱 아이콘의 하루 고리(밤 → 노을 → 한낮)와, 그 안에 담긴 친구의 하늘색 한 장.
제목 · 부제는 iOS 가 카드 아래에 그린다. 글자는 넣지 않는다."""
import math
from pathlib import Path
from PIL import Image, ImageDraw

S, W, H = 2, 1800, 1200
BG_TOP, BG_BOTTOM = (247, 248, 250), (234, 238, 244)
# 아이콘 고리의 색: 위(밤)부터 시계 방향
STOPS = [(0, (12, 20, 38)), (0.12, (52, 74, 110)), (0.25, (136, 166, 202)), (0.4, (52, 138, 200)),
         (0.55, (120, 166, 210)), (0.62, (182, 178, 186)), (0.7, (210, 150, 110)), (0.78, (186, 110, 86)),
         (0.88, (92, 64, 96)), (1.0, (12, 20, 38))]


def ring_color(t):
    for (a, ca), (b, cb) in zip(STOPS, STOPS[1:]):
        if a <= t <= b:
            u = (t - a) / (b - a)
            return tuple(round(x + (y - x) * u) for x, y in zip(ca, cb))
    return STOPS[-1][1]


img = Image.new("RGB", (W * S, H * S))
d = ImageDraw.Draw(img)
for y in range(H * S):
    t = y / (H * S - 1)
    d.line([(0, y), (W * S, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(BG_TOP, BG_BOTTOM)))

cx, cy, outer, inner = W / 2 * S, H / 2 * S, 440 * S, 300 * S
ring = Image.new("RGBA", img.size, (0, 0, 0, 0))
rd = ImageDraw.Draw(ring)
steps = 720
for i in range(steps):
    a0 = -90 + 360 * i / steps
    rd.pieslice([cx - outer, cy - outer, cx + outer, cy + outer], a0, a0 + 360 / steps + 0.6, fill=ring_color(i / steps) + (255,))
mask = Image.new("L", img.size, 0)
md = ImageDraw.Draw(mask)
md.ellipse([cx - outer, cy - outer, cx + outer, cy + outer], fill=255)
md.ellipse([cx - inner, cy - inner, cx + inner, cy + inner], fill=0)
img.paste(ring, (0, 0), mask)
# 고리 안: 담긴 하늘 한 장
sky_r = 230 * S
sky = Image.new("RGB", img.size)
sd = ImageDraw.Draw(sky)
for y in range(int(cy - sky_r), int(cy + sky_r) + 1):
    t = (y - (cy - sky_r)) / (2 * sky_r)
    sd.line([(cx - sky_r, y), (cx + sky_r, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip((150, 196, 236), (70, 150, 214))))
smask = Image.new("L", img.size, 0)
ImageDraw.Draw(smask).ellipse([cx - sky_r, cy - sky_r, cx + sky_r, cy + sky_r], fill=255)
img.paste(sky, (0, 0), smask)
img.resize((W, H), Image.LANCZOS).save(Path(__file__).with_name("card.png"))

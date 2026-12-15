"""アイコン：昼の空と雪の校庭。赤い帽子の子が投げた雪玉の弧（点線）が、黄色の旗の前の雪の壁で止まる。1024×1024・透過なし"""
from PIL import Image, ImageDraw
import math, sys
S = 1024
img = Image.new('RGB', (S, S))
d = ImageDraw.Draw(img)
for y in range(S):
    t = y / S
    sky = (169, 212, 242); snow = (247, 250, 253)
    c = tuple(int(sky[i] + (snow[i] - sky[i]) * min(1, t * 1.6)) for i in range(3))
    d.line([(0, y), (S, y)], fill=c)
# 雪の丘
d.ellipse([-300, 600, 1324, 1500], fill=(247, 250, 253), outline=(196, 215, 234), width=10)
def shadow(cx, cy, w):
    d.ellipse([cx - w, cy - w * 0.22, cx + w, cy + w * 0.22], fill=(196, 215, 234))
# 旗（右）
shadow(800, 820, 90)
d.rounded_rectangle([772, 470, 798, 820], radius=8, fill=(154, 106, 61), outline=(110, 72, 38), width=6)
d.polygon([(798, 480), (960, 500), (950, 620), (798, 610)], fill=(243, 193, 47), outline=(200, 149, 26))
# 雪の壁（真ん中）
shadow(600, 830, 130)
d.rounded_rectangle([490, 690, 710, 830], radius=36, fill=(196, 215, 234), outline=(157, 184, 212), width=8)
d.rounded_rectangle([490, 690, 710, 780], radius=36, fill=(255, 255, 255), outline=(157, 184, 212), width=8)
d.line([(600, 780), (600, 826)], fill=(157, 184, 212), width=6)
# 子（左）：体・顔・赤いニット帽・ぼんぼり
shadow(250, 860, 120)
d.rounded_rectangle([160, 585, 340, 850], radius=80, fill=(216, 68, 58), outline=(164, 45, 39), width=8)
d.rounded_rectangle([165, 575, 335, 615], radius=20, fill=(243, 193, 47))
d.ellipse([170, 440, 330, 600], fill=(246, 211, 181), outline=(180, 140, 110), width=5)
d.ellipse([215, 510, 235, 535], fill=(30, 51, 80)); d.ellipse([265, 510, 285, 535], fill=(30, 51, 80))
d.pieslice([160, 400, 340, 560], 180, 360, fill=(216, 68, 58), outline=(164, 45, 39), width=7)
d.rounded_rectangle([150, 465, 350, 500], radius=17, fill=(164, 45, 39))
d.ellipse([222, 360, 278, 416], fill=(255, 255, 255), outline=(164, 45, 39), width=6)
# 弧（点線）と雪玉
ax, ay, bx, by = 330, 600, 590, 700
pts = []
for i in range(0, 41):
    t = i / 40
    x = ax + (bx - ax) * t; y = ay + (by - ay) * t - 330 * 4 * t * (1 - t)
    pts.append((x, y))
for i in range(0, 40, 2):
    d.line([pts[i], pts[i + 1]], fill=(255, 255, 255), width=30)
for i in range(0, 40, 2):
    d.line([pts[i], pts[i + 1]], fill=(238, 106, 31), width=16)
x, y = pts[30]
d.ellipse([x - 44, y - 44, x + 44, y + 44], fill=(255, 255, 255), outline=(157, 184, 212), width=8)
img.save(sys.argv[1] if len(sys.argv) > 1 else 'App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png')

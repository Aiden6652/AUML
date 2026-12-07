#!/usr/bin/env python3
"""生成 Nebula Launcher 的 iOS app icon (1024x1024)。
深空星云背景 + 中心发光星核 + 启动三角，4x 超采样抗锯齿。
纯本地生成，无外部素材，产出可自由用于 AGPL-3.0 项目。"""
from PIL import Image, ImageDraw, ImageFilter
import math, random

S = 1024
SS = 4                      # 超采样
W = S * SS
random.seed(20261208)

def lerp(a, b, t): return a + (b - a) * t

# ---------- 1. 深空背景：径向渐变 + 斜向色晕 ----------
img = Image.new("RGB", (W, W))
px = img.load()
cx, cy = W * 0.5, W * 0.46
maxr = math.hypot(W, W) * 0.62
for y in range(W):
    for x in range(W):
        r = math.hypot(x - cx, y - cy) / maxr
        t = min(1.0, r)
        # 中心深靛蓝 -> 边缘近黑
        base = (int(lerp(26, 6, t)), int(lerp(16, 8, t)), int(lerp(48, 20, t)))
        px[x, y] = base

# ---------- 2. 星云色晕（多层模糊椭圆）----------
neb = Image.new("RGBA", (W, W), (0, 0, 0, 0))
nd = ImageDraw.Draw(neb)
clouds = [
    (cx - W*0.16, cy - W*0.05, W*0.30, (120, 60, 220, 90)),   # 紫
    (cx + W*0.17, cy + W*0.06, W*0.26, (40, 190, 220, 80)),   # 青
    (cx + W*0.02, cy - W*0.20, W*0.22, (220, 70, 160, 70)),   # 品红
    (cx - W*0.05, cy + W*0.20, W*0.28, (60, 100, 240, 70)),   # 蓝
]
for nx, ny, nr, col in clouds:
    nd.ellipse([nx-nr, ny-nr, nx+nr, ny+nr], fill=col)
neb = neb.filter(ImageFilter.GaussianBlur(W * 0.06))
img = Image.alpha_composite(img.convert("RGBA"), neb)

# ---------- 3. 星点 ----------
stars = Image.new("RGBA", (W, W), (0, 0, 0, 0))
sd = ImageDraw.Draw(stars)
for _ in range(260):
    sx = random.uniform(0, W); sy = random.uniform(0, W)
    sr = random.uniform(0.6, 2.4) * SS
    a = random.randint(90, 220)
    sd.ellipse([sx-sr, sy-sr, sx+sr, sy+sr], fill=(255, 255, 255, a))
# 几颗亮星带十字光芒
for _ in range(6):
    sx = random.uniform(W*0.1, W*0.9); sy = random.uniform(W*0.1, W*0.85)
    sr = random.uniform(2.0, 3.4) * SS
    sd.ellipse([sx-sr, sy-sr, sx+sr, sy+sr], fill=(255, 255, 255, 235))
    sd.line([sx-sr*4, sy, sx+sr*4, sy], fill=(255, 255, 255, 60), width=SS)
    sd.line([sx, sy-sr*4, sx, sy+sr*4], fill=(255, 255, 255, 60), width=SS)
img = Image.alpha_composite(img, stars)

# ---------- 4. 发光星核（中心光晕）----------
glow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
gr = W * 0.20
gd.ellipse([cx-gr, cy-gr, cx+gr, cy+gr], fill=(150, 200, 255, 130))
glow = glow.filter(ImageFilter.GaussianBlur(W * 0.05))
img = Image.alpha_composite(img, glow)

# ---------- 5. 中心启动三角（圆角三角形，白色渐变）----------
d = ImageDraw.Draw(img)
tri_cy = cy + W * 0.01
R = W * 0.155
pts = [
    (cx - R*0.52, tri_cy - R*0.92),
    (cx - R*0.52, tri_cy + R*0.92),
    (cx + R*1.02, tri_cy),
]
# 外发光
shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
shd = ImageDraw.Draw(shadow)
shd.polygon(pts, fill=(210, 235, 255, 200))
shadow = shadow.filter(ImageFilter.GaussianBlur(W * 0.018))
img = Image.alpha_composite(img, shadow)
d = ImageDraw.Draw(img)
d.polygon(pts, fill=(245, 250, 255, 255))
# 三角内高光描边
d.line(pts + [pts[0]], fill=(255, 255, 255, 255), width=int(2*SS), joint="curve")

# ---------- 6. 环绕轨道弧（暗示 JIT/调试环）----------
ring = Image.new("RGBA", (W, W), (0, 0, 0, 0))
rd = ImageDraw.Draw(ring)
rr = W * 0.34
bbox = [cx-rr, cy-rr, cx+rr, cy+rr]
rd.arc(bbox, start=200, end=340, fill=(120, 220, 255, 150), width=int(3.5*SS))
rd.arc(bbox, start=20, end=160, fill=(200, 130, 255, 120), width=int(3.5*SS))
# 轨道端点光点
for ang in (200, 340, 20, 160):
    a = math.radians(ang)
    ox = cx + rr*math.cos(a); oy = cy + rr*math.sin(a)
    orr = W*0.010
    rd.ellipse([ox-orr, oy-orr, ox+orr, oy+orr], fill=(255, 255, 255, 230))
ring = ring.filter(ImageFilter.GaussianBlur(W*0.0015))
img = Image.alpha_composite(img, ring)

# ---------- 7. 缩到目标尺寸并裁圆角（iOS superellipse 近似）----------
img = img.resize((S, S), Image.LANCZOS).convert("RGBA")
mask = Image.new("L", (S, S), 0)
md = ImageDraw.Draw(mask)
# iOS 图标圆角半径约 22%
md.rounded_rectangle([0, 0, S-1, S-1], radius=int(S*0.223), fill=255)
out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
out.paste(img, (0, 0), mask)
out.save("/workspace/NebulaLauncher/assets/AppIcon-1024.png")
print("OK", out.size, "/workspace/NebulaLauncher/assets/AppIcon-1024.png")

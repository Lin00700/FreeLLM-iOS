"""Draw the 1024pt app icon: paper, ink enso, LLM, cinnabar seal."""
import math, random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

S = 1024
random.seed(7)
img = Image.new("RGB", (S, S), (246, 243, 236))
d = ImageDraw.Draw(img, "RGBA")

# warm paper gradient
for y in range(S):
    t = y / S
    r = int(248 - 12 * t)
    g = int(245 - 14 * t)
    b = int(236 - 18 * t)
    d.line([(0, y), (S, y)], fill=(r, g, b, 255))

# paper grain
for _ in range(24000):
    x = random.randint(0, S - 1)
    y = random.randint(0, S - 1)
    a = random.randint(4, 12)
    d.point((x, y), fill=(120, 110, 92, a))

# soft ink wash behind
wash = Image.new("RGBA", (S, S), (0, 0, 0, 0))
wd = ImageDraw.Draw(wash)
wd.ellipse([-140, -180, 620, 560], fill=(52, 62, 70, 26))
wd.ellipse([520, 560, 1180, 1200], fill=(30, 32, 34, 20))
wash = wash.filter(ImageFilter.GaussianBlur(90))
img = Image.alpha_composite(img.convert("RGBA"), wash)
d = ImageDraw.Draw(img, "RGBA")

# ink enso: varying-width arc
cx, cy, radius = 512, 512, 336
start_deg, end_deg = -70, 268
steps = 1400
for i in range(steps):
    t = i / (steps - 1)
    ang = math.radians(start_deg + (end_deg - start_deg) * t)
    taper = math.sin(math.pi * min(1.0, t * 1.02)) ** 0.55
    width = 10 + 52 * taper
    r = radius + math.sin(t * 9.0) * 5 + random.uniform(-2.2, 2.2)
    x = cx + r * math.cos(ang)
    y = cy + r * math.sin(ang)
    alpha = int(30 + 205 * taper)
    w = width * random.uniform(0.88, 1.12)
    d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2],
              fill=(26, 28, 31, min(255, alpha)))

# dry-brush speckles along the ring
for _ in range(2600):
    ang = math.radians(random.uniform(start_deg, end_deg))
    r = radius + random.uniform(-34, 34)
    x = cx + r * math.cos(ang)
    y = cy + r * math.sin(ang)
    s = random.uniform(0.8, 3.2)
    d.ellipse([x, y, x + s, y + s], fill=(26, 28, 31, random.randint(20, 90)))

# LLM lettering
font_path = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
font = ImageFont.truetype(font_path, 268)
text = "LLM"
bbox = d.textbbox((0, 0), text, font=font)
tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
tx = (S - tw) / 2 - bbox[0]
ty = (S - th) / 2 - bbox[1] - 26
d.text((tx + 4, ty + 6), text, font=font, fill=(30, 32, 34, 34))
d.text((tx, ty), text, font=font, fill=(24, 26, 29, 255))

# subtitle
small = ImageFont.truetype(font_path, 54)
sub = "免 费 入 口"
bbox2 = d.textbbox((0, 0), sub, font=small)
sw = bbox2[2] - bbox2[0]
d.text(((S - sw) / 2 - bbox2[0], 652), sub, font=small, fill=(60, 64, 66, 200))

# cinnabar seal
seal = Image.new("RGBA", (176, 176), (0, 0, 0, 0))
sd = ImageDraw.Draw(seal)
sd.rounded_rectangle([0, 0, 175, 175], radius=28, fill=(184, 59, 42, 255))
sd.rounded_rectangle([10, 10, 165, 165], radius=22, outline=(246, 235, 220, 120), width=4)
seal_font = ImageFont.truetype(font_path, 104)
sb = sd.textbbox((0, 0), "免", font=seal_font)
sd.text(((176 - (sb[2] - sb[0])) / 2 - sb[0], (176 - (sb[3] - sb[1])) / 2 - sb[1] - 4),
        "免", font=seal_font, fill=(248, 240, 228, 255))
seal = seal.rotate(-5, expand=True, resample=Image.BICUBIC)
img.alpha_composite(seal, (706, 702))

# vignette
vig = Image.new("L", (S, S), 0)
vd = ImageDraw.Draw(vig)
vd.ellipse([-220, -220, S + 220, S + 220], fill=255)
vig = vig.filter(ImageFilter.GaussianBlur(160))
dark = Image.new("RGBA", (S, S), (30, 26, 20, 40))
img = Image.composite(img, Image.alpha_composite(img, dark), vig)

img.convert("RGB").save("FreeLLM/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png", "PNG")
print("saved icon")

"""Экспорт программы тренировок и иллюстраций в ресурсы iOS-приложения."""
import json, os, re, shutil
from PIL import Image, ImageDraw, ImageFont

SRC = "/root/.hermes/cache/scratch/gym"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "App", "Resources")
os.makedirs(RES, exist_ok=True)

ns = {"__file__": os.path.join(SRC, "build.py")}
exec(open(os.path.join(SRC, "build.py"), encoding="utf-8").read().split("def card")[0], ns)
REST = {"a1w":150,"a2":120,"a3":120,"a4d":105,"a5":75,"a6":75,"a7":60,
        "b1":120,"b2":120,"b3":105,"b4":120,"b5":75,"b6":75,"b7":60}

def conv(lst, prefix):
    out = []
    for i, e in enumerate(lst):
        m = re.match(r"(\d+)\s*×\s*([\d–\-]+)", e["sets"])
        out.append(dict(id=f"{prefix}{i+1}", name=e["name"], sets=int(m.group(1)), reps=m.group(2),
                        equipment=e["eq"], muscles=e["mus"], technique=e["tech"], note=e.get("note", ""),
                        rest=REST[e["img"]], image=e["img"]))
        for k in (1, 2):
            im = Image.open(f"{SRC}/out/{e['img']}_{k}.jpg"); im.thumbnail((640, 520))
            im.save(os.path.join(RES, f"{e['img']}_{k}.jpg"), quality=82)
    return out

program = {"days": [
    {"id": "A", "letter": "А", "title": "День А", "subtitle": "Грудь, плечи, трицепс, ноги, пресс", "exercises": conv(ns["A"], "А")},
    {"id": "B", "letter": "Б", "title": "День Б", "subtitle": "Спина, бицепс, задняя поверхность бедра, икры", "exercises": conv(ns["B"], "Б")},
]}
json.dump(program, open(os.path.join(RES, "program.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)

# App icon 1024x1024 (single-size)
icon_dir = os.path.join(ROOT, "App", "Assets.xcassets", "AppIcon.appiconset")
os.makedirs(icon_dir, exist_ok=True)
S = 1024
img = Image.new("RGB", (S, S), (15, 23, 42))
d = ImageDraw.Draw(img)
for r in range(S // 2, 0, -4):  # soft radial glow
    c = int(15 + (34 - 15) * (1 - r / (S / 2)) * 0.6)
    d.ellipse([S/2 - r, S/2 - r, S/2 + r, S/2 + r], fill=(c, 23 + int(40 * (1 - r / (S / 2))), 42 + int(20 * (1 - r / (S / 2)))))
# stopwatch ring (orange) with crown at top
o = (245, 158, 11)
d.ellipse([152, 182, 872, 902], outline=(51, 65, 85), width=44)
d.arc([152, 182, 872, 902], -90, 180, fill=o, width=44)
d.rounded_rectangle([452, 92, 572, 150], 16, fill=o)
d.rectangle([494, 140, 530, 190], fill=o)
# dumbbell inside
g = (34, 197, 94)
cy = 542
d.rounded_rectangle([330, cy - 22, 694, cy + 22], 14, fill=(226, 232, 240))
for x0 in (300, 644):
    d.rounded_rectangle([x0, cy - 120, x0 + 80, cy + 120], 24, fill=g)
for x0 in (262, 724):
    d.rounded_rectangle([x0, cy - 75, x0 + 38, cy + 75], 14, fill=g)
img.save(os.path.join(icon_dir, "icon-1024.png"))
json.dump({"images": [{"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
           "info": {"author": "xcode", "version": 1}}, open(os.path.join(icon_dir, "Contents.json"), "w"), indent=1)
json.dump({"info": {"author": "xcode", "version": 1}}, open(os.path.join(ROOT, "App", "Assets.xcassets", "Contents.json"), "w"), indent=1)
acc = os.path.join(ROOT, "App", "Assets.xcassets", "AccentColor.colorset"); os.makedirs(acc, exist_ok=True)
json.dump({"colors": [{"idiom": "universal", "color": {"color-space": "srgb", "components": {"red": "0.133", "green": "0.773", "blue": "0.369", "alpha": "1.000"}}}],
           "info": {"author": "xcode", "version": 1}}, open(os.path.join(acc, "Contents.json"), "w"), indent=1)
print("exercises:", sum(len(d["exercises"]) for d in program["days"]), "images:", len([f for f in os.listdir(RES) if f.endswith(".jpg")]))

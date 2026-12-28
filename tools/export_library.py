#!/usr/bin/env python3
"""Собирает App/Resources/library.json (библиотека упражнений) и plan.json (программа по умолчанию),
копирует иллюстрации. Исходники: program.json (исходные 14 упражнений) и tools/library_src.py."""
import json, os, shutil, sys
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "App", "Resources")
RAW_OUT = "/root/.hermes/cache/scratch/gym/lib_out"   # обрезанные кадры новых упражнений
sys.path.insert(0, os.path.join(ROOT, "tools"))
import library_src as L
import muscles_src as M
from cardio_cards import CARDS
from bodyweight_cards import CARDS as BODYWEIGHT

legacy = json.load(open(os.path.join(ROOT, "tools", "program_v1.json"), encoding="utf-8"))

def split_errors(tech):
    steps, errors = [], ""
    for t in tech:
        if t.startswith("Частые ошибки"):
            errors = t.split(":", 1)[1].strip() if ":" in t else t
        else:
            steps.append(t)
    return steps, errors

library = []
plan_days = []
for d in legacy["days"]:
    items = []
    for e in d["exercises"]:
        lid = e["image"]
        g, eq = L.ORIGINAL[lid]
        steps, errors = split_errors(e["technique"])
        library.append(dict(id=lid, name=e["name"], group=g, equip=eq, muscles=e["muscles"], equipment=e["equipment"],
                            sets=e["sets"], reps=e["reps"], rest=e["rest"],
                            technique=steps + ([f"Частые ошибки: {errors}"] if errors else []),
                            note=e.get("note", ""), image=lid))
        items.append(dict(exerciseID=lid, sets=e["sets"], reps=e["reps"], rest=e["rest"]))
    plan_days.append(dict(id=d["id"], title=d["title"], items=items))

for e in L.E:
    x = dict(e)
    errors = x.pop("errors")
    x["technique"] = list(x["technique"]) + ([f"Частые ошибки: {errors[0].upper() + errors[1:]}"] if errors else [])
    library.append(x)
    for k in (1, 2):
        src = os.path.join(RAW_OUT, f"{e['id']}_{k if e['id'] not in L.SWAP else 3 - k}.jpg")
        dst = os.path.join(RES, f"{e['id']}_{k}.jpg")
        if os.path.isfile(src) or not os.path.isfile(dst):
            shutil.copyfile(src, dst)

for e in library:
    prim, sec = M.EX_MUSCLES[e["id"]]
    e["primary"], e["secondary"] = prim, sec

library.extend(CARDS)
library.extend(BODYWEIGHT)
groups = [*L.GROUPS, "Кардио"]
ids = [e["id"] for e in library]
assert len(ids) == len(set(ids)), "дубли id"
for e in library:
    assert e["group"] in groups and e["equip"] in L.EQUIP, e["id"]
    keys = {m[0] for m in M.MUSCLES}
    assert e["primary"] and set(e["primary"] + e["secondary"]) <= keys, e["id"]
    for k in (1, 2):
        p = os.path.join(RES, f"{e['image']}_{k}.jpg")
        assert os.path.exists(p), p
        Image.open(p).verify()

out = dict(groups=groups, equip=L.EQUIP, legacyIDs=L.LEGACY_IDS, exercises=library)
json.dump(out, open(os.path.join(RES, "library.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
body = json.load(open(os.path.join(ROOT, "tools", "body_src.json")))
shapes = {side: [dict(key=M.BODY_KEYS.get(it["muscle"]), polys=it["polys"]) for it in items] for side, items in body.items()}
muscles = [dict(key=k, name=n, latin=la, location=loc, function=fn, tip=tip) for k, n, la, loc, fn, tip in M.MUSCLES]
for m in muscles:
    m["exerciseCount"] = sum(1 for e in library if m["key"] in e["primary"] + e["secondary"])
json.dump(dict(muscles=muscles, front=shapes["front"], back=shapes["back"]),
          open(os.path.join(RES, "atlas.json"), "w", encoding="utf-8"), ensure_ascii=False)
json.dump(dict(days=plan_days), open(os.path.join(RES, "plan.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
old = os.path.join(RES, "program.json")
if os.path.exists(old):
    os.remove(old)
size = sum(os.path.getsize(os.path.join(RES, f)) for f in os.listdir(RES))
print("atlas:", [(m["key"], m["exerciseCount"]) for m in muscles])
print(f"library: {len(library)} упражнений, plan: {[len(d['items']) for d in plan_days]}, ресурсы {size/1e6:.2f} МБ")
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
        shutil.copyfile(src, dst)

ids = [e["id"] for e in library]
assert len(ids) == len(set(ids)), "дубли id"
for e in library:
    assert e["group"] in L.GROUPS and e["equip"] in L.EQUIP, e["id"]
    for k in (1, 2):
        p = os.path.join(RES, f"{e['image']}_{k}.jpg")
        assert os.path.exists(p), p
        Image.open(p).verify()

out = dict(groups=L.GROUPS, equip=L.EQUIP, legacyIDs=L.LEGACY_IDS, exercises=library)
json.dump(out, open(os.path.join(RES, "library.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
json.dump(dict(days=plan_days), open(os.path.join(RES, "plan.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
old = os.path.join(RES, "program.json")
if os.path.exists(old):
    os.remove(old)
size = sum(os.path.getsize(os.path.join(RES, f)) for f in os.listdir(RES))
print(f"library: {len(library)} упражнений, plan: {[len(d['items']) for d in plan_days]}, ресурсы {size/1e6:.2f} МБ")

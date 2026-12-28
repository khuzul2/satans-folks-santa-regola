#!/usr/bin/env python3
"""Writes content/actors/{amb_,npc_}*.tres, content/schedules/sch_*.tres and content/rules/village_looks.tres from
content_src/village/people.json (M3-06).
Run from anywhere: python tools/village/build_people.py"""
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCE = ROOT / "content_src" / "village" / "people.json"
PROFILES = {
    "en_villager": {"scene": "en_villager", "brain": "villager", "health": 40.0, "armour": 0.0, "weapon": ""},
    "en_watchman": {"scene": "en_watchman", "brain": "watchman", "health": 60.0, "armour": 0.1, "weapon": "wpn_sword"},
}


def actor(person):
    p = PROFILES[person["profile"]]
    pid = person["id"]
    child = f'age_group = 1\nage_years = {person["age"]}\n' if person.get("child") else ""
    infant = bool(person.get("infant"))
    if infant:
        child += "infant = true\n"
    scene_res = "" if infant else f'[ext_resource type="PackedScene" path="res://scenes/actors/{person.get("scene", p["scene"])}.tscn" id="2"]\n'
    scene = "" if infant else 'scene = ExtResource("2")\n'
    brain = "" if infant else p["brain"]
    return f'''[gd_resource type="Resource" script_class="ActorDef" format=3]

[ext_resource type="Script" path="res://src/contracts/actor_def.gd" id="1"]
{scene_res}
[resource]
script = ExtResource("1")
id = &"{pid}"
name_key = &"{person["name_key"]}"
{child}{scene}brain = &"{brain}"
combat_profile = &"{person["profile"]}"
health = {p["health"]}
armour = {p["armour"]}
severity = 1
poise_max = 100.0
weapon_id = &"{p["weapon"]}"
schedule_id = &"sch_{pid}"
faction = 0
'''


def schedule(person):
    pid = person["id"]
    rows = sorted(((float(h[1:]), h[0] == "L", a, place) for h, a, place in person["day"]), key=lambda r: r[0])
    subs, names = [], []
    for i, (hour, leaves, activity, place) in enumerate(rows):
        name = f"e{i + 1}"
        names.append(f'SubResource("{name}")')
        subs.append(f'''[sub_resource type="Resource" id="{name}"]
script = ExtResource("2")
from_hour = {hour}
activity = &"{activity}"
place_id = &"{place}"
''' + ("leaves = true\n" if leaves else "")
                    + ("younger = true\n" if person.get("younger") else ""))
    return f'''[gd_resource type="Resource" script_class="ScheduleDef" format=3]

[ext_resource type="Script" path="res://src/contracts/schedule_def.gd" id="1"]
[ext_resource type="Script" path="res://src/ai/village/village_entry.gd" id="2"]
[ext_resource type="Script" path="res://src/contracts/schedule_entry.gd" id="3"]

''' + "\n".join(subs) + f'''
[resource]
script = ExtResource("1")
id = &"sch_{pid}"
entries = Array[ExtResource("3")]([{", ".join(names)}])
'''


def looks(doc):
    """Who wears which film body (VillageLooks): the wardrobe, and sex, stage and own body of every grown person."""
    rows = {p["id"]: {"sex": p["sex"], "stage": p["stage"], "wears": p.get("wears", ""),
                      **{k: p[k] for k in ("dye", "dye_of") if k in p}} for p in doc["people"] if not p.get("child")}
    children = {p["id"]: p["sex"] for p in doc["people"] if p.get("child")}
    return f'''[gd_resource type="Resource" script_class="VillageLooks" format=3]

[ext_resource type="Script" path="res://src/ai/village/village_looks.gd" id="1"]

[resource]
script = ExtResource("1")
wardrobe = {json.dumps(doc["wardrobe"])}
people = {json.dumps(rows)}
child_bodies = {json.dumps(doc["child_bodies"])}
child_sex = {json.dumps(children)}
child_dyes = {json.dumps(doc["child_dyes"])}
'''


def material(body, dye):
    return ROOT / "assets" / "forged" / "materials" / "characters" / f"mat_{body}_{dye}_skin.tres"


def check(doc):
    """What must hold of the source before anything is written."""
    for family, row in doc["wardrobe"].items():
        for dye in row["dyes"]:
            assert not dye or material(row["faces"][0], dye).is_file(), f"{family}: no material of dye {dye}"
    for body, dyes in doc["child_dyes"].items():
        for dye in dyes:
            assert not dye or material(body, dye).is_file(), f"{body}: no material of dye {dye}"
    people = doc["people"]
    houses = {h["house"] for h in doc["households"]}
    ids = [p["id"] for p in people]
    assert len(ids) == len(set(ids)), "an id twice"
    for p in people:
        pid = p["id"]
        assert p["house"] in houses, f"{pid}: no household {p['house']}"
        if p.get("child"):
            assert 0 <= p["age"] <= 16, f"{pid}: age"
            assert bool(p.get("infant")) == (p["age"] < 3), f"{pid}: who is under three is an infant, and nobody else"
            assert p["profile"] == "en_villager" and not p.get("younger"), f"{pid}: a child is no watchman and no grown one"
            assert p.get("sex") in ("m", "f") and len(doc["child_bodies"][p["sex"]]) == 3, f"{pid}: sex, and a body for each age"
            assert p["name_key"] in ("AMB_CHILD_NAME", "AMB_INFANT_NAME"), f"{pid}: no proper names"
            assert any(o["house"] == p["house"] and not o.get("child") for o in people), f"{pid}: no grown person in the house"
        else:
            assert "age" not in p and "infant" not in p, f"{pid}: a grown person with a child's mark"
            assert p.get("sex") in ("m", "f") and p.get("stage") in ("young", "grown", "old"), f"{pid}: sex and stage"
            family = f"{p['sex']}_{p['stage']}"
            if "dye" in p or "dye_of" in p:
                assert p.get("wears") and p.get("dye"), f"{pid}: a dye goes with a body of one's own"
                cloth = p.get("dye_of", p["wears"])
                assert material(cloth, p["dye"]).is_file(), f"{pid}: no material of {cloth} in {p['dye']}"
            assert p.get("wears") or family in doc["wardrobe"], f"{pid}: no wardrobe for {family}"


def main():
    doc = json.loads(SOURCE.read_text(encoding="utf-8"))
    check(doc)
    people = doc["people"]
    for person in people:
        (ROOT / "content" / "actors" / f'{person["id"]}.tres').write_text(actor(person), encoding="utf-8", newline="\n")
        (ROOT / "content" / "schedules" / f'sch_{person["id"]}.tres').write_text(schedule(person), encoding="utf-8", newline="\n")
    (ROOT / "content" / "rules" / "village_looks.tres").write_text(looks(doc), encoding="utf-8", newline="\n")
    print(f"built {len(people)} people")


if __name__ == "__main__":
    main()

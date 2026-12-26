#!/usr/bin/env python3
"""Writes content/actors/{amb_,npc_}*.tres and content/schedules/sch_*.tres from content_src/village/people.json (M3-06).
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
    return f'''[gd_resource type="Resource" script_class="ActorDef" format=3]

[ext_resource type="Script" path="res://src/contracts/actor_def.gd" id="1"]
[ext_resource type="PackedScene" path="res://scenes/actors/{p["scene"]}.tscn" id="2"]

[resource]
script = ExtResource("1")
id = &"{pid}"
name_key = &"{person["name_key"]}"
scene = ExtResource("2")
brain = &"{p["brain"]}"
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
                    + ("child_later = true\n" if person.get("child_later") else ""))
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


def main():
    people = json.loads(SOURCE.read_text(encoding="utf-8"))["people"]
    for person in people:
        (ROOT / "content" / "actors" / f'{person["id"]}.tres').write_text(actor(person), encoding="utf-8", newline="\n")
        (ROOT / "content" / "schedules" / f'sch_{person["id"]}.tres').write_text(schedule(person), encoding="utf-8", newline="\n")
    print(f"built {len(people)} people")


if __name__ == "__main__":
    main()

"""P3-E: point the ambush archetypes at their own clip sets and body variants, and make the actor defs / scenes of the new night enemies.
Idempotent: python tools/forge/wire_enemy_actors.py"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ACT = ROOT / "content" / "actors"
SCN = ROOT / "scenes" / "actors"
CLIPS = ROOT / "assets" / "forged" / "characters" / "clips"
CH = "res://assets/forged/characters/"


def hit(set_name: str, clip: str) -> tuple:
    d = json.load(open(CLIPS / f"{set_name}_clips.json"))["clips"][clip]
    return d["hit"][0], d["hit"][1]


def glb(i: str) -> str:
    return f'"{CH}{i}/{i}.glb"'


# set, logical clips, attack clip per existing attack id, extra attacks, models
EXISTING = {
    "struck": dict(set="struck", idle="Struck_Idle", walk="Struck_Walk", run="Struck_Run", hit="Struck_Hit", death="Struck_Death",
                   attacks={"rake": "Struck_Flail"}, models=["en_struck", "en_struck_b", "en_struck_c"]),
    "shade": dict(set="shade", idle="Shade_Idle", walk="Shade_Walk", run="Shade_Skitter", hit="Shade_Hit", death="Shade_Death",
                  attacks={"rake": "Shade_Lunge"}, models=["en_shade", "en_shade_b"]),
    "demon": dict(set="demon", idle="Demon_Idle", walk="Demon_Walk", run="Demon_Run", hit="Demon_Hit", death="Demon_Death",
                  attacks={"rake": "Demon_Smash"}, models=["en_demon", "en_demon_b"]),
    "brigand": dict(set="brigand", idle="Brigand_Idle", walk="Brigand_Walk", run="Brigand_Run", hit="Brigand_Hit", death="Brigand_Death", block="Brigand_Block",
                    attacks={"slash": "Brigand_Thrust", "overhead": "Brigand_Overhead"}, models=["en_brigand", "en_brigand_b", "en_brigand_c"]),
    "revived": dict(set="revived", idle="Revived_Idle", walk="Revived_Walk", run="Revived_Walk", hit="Revived_Hit", death="Revived_Death",
                    attacks={"rake": "Revived_Swipe"}, models=["en_revived", "en_revived_b", "en_revived_c"]),
    # elites keep their sword attack clips (the sword weapon drives them) but move like their kind
    "elite_struck": dict(set="struck", idle="Struck_Idle", walk="Struck_Walk", run="Struck_Run", hit="Struck_Hit", death="Struck_Death",
                         attacks={}, models=["en_elite_struck"]),
    "elite_brigand": dict(set="brigand", idle="Brigand_Idle", walk="Brigand_Walk", run="Brigand_Run", hit="Brigand_Hit", death="Brigand_Death", block="Brigand_Block",
                          attacks={}, models=["en_elite_brigand"]),
    "elite_revived": dict(set="revived", idle="Revived_Idle", walk="Revived_Walk", run="Revived_Walk", hit="Revived_Hit", death="Revived_Death",
                          attacks={}, models=["en_elite_revived"]),
}


def set_clip_map(text: str, spec: dict) -> str:
    m = re.search(r"^clips = Dictionary\[StringName, StringName\]\(\{(.*)\}\)$", text, re.M)
    pairs = dict(re.findall(r'&"(\w+)": &"(\w+)"', m.group(1)))
    pairs.update({"idle": spec["idle"], "walk": spec["walk"], "run": spec["run"], "stagger": spec["hit"], "flinch": spec["hit"], "death": spec["death"]})
    if "block" in spec:
        pairs["block"] = spec["block"]
    body = ", ".join(f'&"{k}": &"{v}"' for k, v in pairs.items())
    return text[:m.start()] + f"clips = Dictionary[StringName, StringName]({{{body}}})" + text[m.end():]


def patch_attacks(text: str, spec: dict) -> str:
    for atk_id, clip in spec["attacks"].items():
        pat = re.compile(r'(\[sub_resource type="Resource" id="Atk\d+"\]\nscript = ExtResource\("atk"\)\nid = &"' + atk_id + r'"\n)(.*?)(?=\n\n)', re.S)
        m = pat.search(text)
        if m is None:
            continue
        body = m.group(2)
        a, b = hit(spec["set"], clip)
        body = re.sub(r'^clip = &"\w+"$', f'clip = &"{clip}"', body, flags=re.M)
        body = re.sub(r"^windup_s = [\d.]+$", f"windup_s = {max(0.3, round(a, 2))}", body, flags=re.M)
        body = re.sub(r"^clip_hit_(start|end)_s = [\d.]+\n", "", body, flags=re.M)
        body = re.sub(r"^(clip = .*\n)", rf"\1clip_hit_start_s = {a}\nclip_hit_end_s = {b}\n", body, flags=re.M)
        text = text[:m.start()] + m.group(1) + body + text[m.end():]
    return text


def wire_existing() -> None:
    for name, spec in EXISTING.items():
        p = ACT / f"arch_{name}.tres"
        t = p.read_text(encoding="utf-8")
        t = set_clip_map(t, spec)
        t = patch_attacks(t, spec)
        t = re.sub(r"^clip_library = .*\n", "", t, flags=re.M)
        t = re.sub(r"^model_candidates = .*$", "model_candidates = Array[String]([" + ", ".join(glb(i) for i in spec["models"]) + "])\nclip_library = \"" + CH + "clips/" + spec["set"] + "_clips.res\"", t, flags=re.M)
        p.write_text(t, encoding="utf-8", newline="\n")


NEW = {
    # id: (set, idle, walk, attack, death, hit, speed, capsule radius, height, health, damage, stagger, reach)
    "en_straw_man": ("straw_man", "Straw_Idle", "Straw_Walk", "Straw_Attack", "Straw_Death", "Straw_Hit", 1.5, 0.4, 1.9, 6.0, 7.0, 18.0, 1.4),
    "en_penitent": ("penitent", "Penitent_Idle", "Penitent_Walk", "Penitent_Attack", "Penitent_Death", "Penitent_Hit", 1.4, 0.32, 1.8, 7.0, 9.0, 22.0, 2.4),
    "en_cross_bearer": ("cross_bearer", "Cross_Idle", "Cross_Walk", "Cross_Attack", "Cross_Death", "Cross_Hit", 0.9, 0.42, 1.8, 14.0, 16.0, 40.0, 1.9),
    "en_sister": ("sister", "Sister_Idle", "Sister_Walk", "Sister_Attack", "Sister_Death", "Sister_Hit", 1.1, 0.34, 2.1, 12.0, 12.0, 30.0, 1.7),
    "en_thrall": ("thrall", "Thrall_Idle", "Thrall_Walk", "Thrall_Attack", "Thrall_Death", "Thrall_Hit", 1.2, 0.32, 1.8, 6.0, 7.0, 20.0, 1.5),
}


def make_new() -> None:
    base_arch = (ACT / "arch_struck.tres").read_text(encoding="utf-8")
    base_def = (ACT / "en_struck.tres").read_text(encoding="utf-8")
    base_scn = (SCN / "en_struck.tscn").read_text(encoding="utf-8")
    for i, (set_name, idle, walk, atk, death, hurt, speed, rad, height, hp, dmg, stg, reach) in NEW.items():
        short = i[3:]
        a, b = hit(set_name, atk)
        t = base_arch.replace("arch_struck", f"arch_{short}")
        t = set_clip_map(t, dict(idle=idle, walk=walk, run=walk, hit=hurt, death=death))
        t = re.sub(r'^id = &"rake"$', f'id = &"{short}_strike"', t, flags=re.M)
        t = re.sub(r'^clip = &"\w+"$', f'clip = &"{atk}"', t, flags=re.M)
        t = re.sub(r"^windup_s = [\d.]+$", f"windup_s = {max(0.3, round(a, 2))}", t, flags=re.M)
        t = re.sub(r"^clip_hit_start_s = [\d.]+$", f"clip_hit_start_s = {a}", t, flags=re.M)
        t = re.sub(r"^clip_hit_end_s = [\d.]+$", f"clip_hit_end_s = {b}", t, flags=re.M)
        t = re.sub(r"^max_range = [\d.]+$", f"max_range = {reach}", t, flags=re.M)
        t = re.sub(r"^reach_m = [\d.]+$", f"reach_m = {reach - 0.1}", t, flags=re.M)
        t = re.sub(r"^damage = [\d.]+$", f"damage = {dmg}", t, flags=re.M)
        t = re.sub(r"^stagger = [\d.]+$", f"stagger = {stg}", t, flags=re.M)
        t = re.sub(r"^walk_speed = [\d.]+$", f"walk_speed = {speed}", t, flags=re.M)
        t = re.sub(r"^run_speed = [\d.]+$", f"run_speed = {round(speed * 2.0, 2)}", t, flags=re.M)
        t = re.sub(r"^model_candidates = .*$", f"model_candidates = Array[String]([{glb(i)}])\nclip_library = \"{CH}clips/{set_name}_clips.res\"", t, flags=re.M)
        (ACT / f"arch_{short}.tres").write_text(t, encoding="utf-8", newline="\n")
        d = base_def.replace("en_struck", i).replace("EN_STRUCK_NAME", f"EN_{short.upper()}_NAME").replace("health = 8.0", f"health = {hp}")
        (ACT / f"{i}.tres").write_text(d, encoding="utf-8", newline="\n")
        s = base_scn.replace("en_villager/en_villager.glb", f"{i}/{i}.glb").replace("EnStruck", "".join(w.capitalize() for w in i.split("_"))).replace("en_struck", i).replace("arch_struck", f"arch_{short}")
        s = s.replace("radius = 0.32\nheight = 1.8", f"radius = {rad}\nheight = {height}")
        s = s.replace("0, 0.9, 0)", f"0, {round(height / 2, 2)}, 0)")
        (SCN / f"{i}.tscn").write_text(s, encoding="utf-8", newline="\n")


def fix_scales() -> None:
    """The glb's armature_scale carries the size now: the actor scene models stay at unit scale."""
    caps = {"en_demon": (0.42, 2.35), "en_shade": (0.3, 2.3), "en_elite_struck": (0.4, 2.1), "en_elite_brigand": (0.34, 1.85), "en_elite_revived": (0.34, 1.95)}
    for i, (rad, height) in caps.items():
        p = SCN / f"{i}.tscn"
        t = p.read_text(encoding="utf-8")
        t = re.sub(r'(\[node name="Model"[^\n]*\]\ntransform = Transform3D\()-?[\d.]+, 0, 0, 0, [\d.]+, 0, 0, 0, -?[\d.]+', r"\g<1>-1, 0, 0, 0, 1, 0, 0, 0, -1", t)
        t = re.sub(r"(radius = )[\d.]+(\nheight = )[\d.]+", rf"\g<1>{rad}\g<2>{height}", t)
        t = re.sub(r"(Transform3D\(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, )[\d.]+(, 0\)\nshape)", rf"\g<1>{round(height / 2, 2)}\2", t)
        p.write_text(t, encoding="utf-8", newline="\n")


def wire_recorded() -> None:
    """The recorded walks and runs (tools/forge/mocap) replace the keyframed walk and run, after the steps above."""
    moves = json.load(open(ROOT / "content_src" / "characters" / "mocap" / "recorded_moves.json", encoding="utf-8"))
    for spec in moves["bodies"].values():
        if "waits" in spec:
            continue
        p = ACT / f"{spec['archetype']}.tres"
        t = p.read_text(encoding="utf-8")
        for logical in ("walk", "run"):
            t = re.sub(rf'&"{logical}": &"\w+"', f'&"{logical}": &"{spec[logical]["clip"]}"', t)
        library = f'clip_library = "{CH}clips/{spec["set"]}_clips.res"'
        if re.search(r"^clip_library = ", t, flags=re.M):
            t = re.sub(r"^clip_library = .*$", library, t, flags=re.M)
        else:
            t = re.sub(r"^(walk_speed = )", lambda m: library + "\n" + m.group(1), t, flags=re.M)
        p.write_text(t, encoding="utf-8", newline="\n")


if __name__ == "__main__":
    wire_existing()
    make_new()
    fix_scales()
    wire_recorded()
    print("wired")

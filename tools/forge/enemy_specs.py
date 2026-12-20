"""What makes each night-ambush creature different (task P3-E). Read by make_enemy_recipes.py: (id, base recipe or None for in place, overrides).

Blender space: Z up, the body faces -Y (back is +Y), left is +X. Heights in metres from the soles: neck 1.56, head top about 1.82, waist 1.07, hip 0.83,
knee 0.54. Hands at rest (T-pose) are at |x| 0.77, z about 1.43. Colour keys of the base recipe plus any new key a piece names.
"""
from __future__ import annotations

SKIN_SORE = "#8A8F5A"
LINEN = "#A59F8B"

# ---------------------------------------------------------------------------------------------------- brigands: men of the rival village
BRIGAND = [
    ("en_brigand", None, {
        "role": "P3-E night-ambush body: a Brigand of the rival village, the hooded raider. Indigo hood and a long dark cape, ochre scarf over the face, one leather pauldron, a crossed strap, a lit torch in the left hand, oiled leather jerkin, mud to the knees.",
        "flame": True,
        "colours": {"wood": "#3E2E1C", "leather": "#3A2A1B", "cloak": "#232C38"},
        "pieces": [
            {"type": "cloak", "key": "cloak", "hem_z": 0.50, "span_deg": 250, "off_top": 0.035, "off_hem": 0.14, "rag": 0.07, "size": "xl", "seed": 3},
            {"type": "pauldron", "key": "leather", "side": "l", "r": [0.14, 0.12, 0.065], "size": "s"},
            {"type": "band", "key": "belt", "z": 1.30, "tilt_m": 0.30, "w": 0.06, "size": "s"},
            {"type": "torch", "key": "wood", "side": "l", "size": "s"},
        ],
    }),
    ("en_brigand_b", "en_brigand", {
        "role": "P3-E night-ambush body: a Brigand, the iron-capped axeman. Rust-red wool sleeves, kettle helm, scavenged breastplate, one huge iron pauldron and a small leather one, a beard, an axe strapped across the back.",
        "seed": 74, "flame": None, "mask": None,
        "colours": {"sleeve": "#6A3A2A", "shirt": "#5C4A38", "tunic": "#2A2622", "hose": "#3A3A32", "iron": "#5A5D60", "iron_dark": "#3A3C3F", "wood": "#4A3622", "hair": "#2B2520"},
        "head": {"type": "hair", "beard": True},
        "pieces": [
            {"type": "helm", "key": "iron", "brim_m": 0.035, "crown_m": 0.05, "low_u": 0.40, "size": "m"},
            {"type": "chest", "key": "iron_dark", "back": True, "size": "m"},
            {"type": "pauldron", "key": "iron", "side": "l", "r": [0.19, 0.15, 0.085], "roll_deg": -30, "spike": True, "spike_key": "iron_dark", "size": "m"},
            {"type": "pauldron", "key": "leather", "side": "r", "r": [0.12, 0.10, 0.055], "size": "s"},
            {"type": "axe", "key": "wood", "blade_key": "iron", "at": [0.0, 0.17, 1.10], "dir": [0.55, 0.0, 1.0], "len_m": 0.95, "size": "s"},
        ],
    }),
    ("en_brigand_c", "en_brigand", {
        "role": "P3-E night-ambush body: a Brigand, the hooded archer. A tall pointed forest-green cowl over the indigo hood, ochre scarf, bow across the back and a quiver, a bandolier strap, leather vambrace.",
        "seed": 77, "flame": None,
        "colours": {"sleeve": "#3E4A3A", "shirt": "#3A3F36", "hood": "#2E3A2C", "cowlg": "#2A3526", "wood": "#4A3622", "fletch": "#B8B0A0", "leather": "#3A2A1B"},
        "pieces": [
            {"type": "cowl", "key": "cowlg", "peak_m": 0.16, "lean_m": 0.07, "open_deg": 80, "fall_m": 0.20, "size": "l"},
            {"type": "cloak", "key": "cowlg", "hem_z": 0.78, "span_deg": 160, "off_top": 0.03, "off_hem": 0.07, "rag": 0.05, "cols": 12, "size": "l", "seed": 5},
            {"type": "bow", "key": "wood", "cord_key": "fletch", "at": [0.02, 0.17, 1.16], "len_m": 1.15, "tilt_deg": 25},
            {"type": "quiver", "key": "leather", "fletch_key": "fletch", "at": [-0.09, 0.18, 1.22]},
            {"type": "band", "key": "belt", "z": 1.30, "tilt_m": -0.28, "w": 0.055, "size": "s"},
        ],
    }),
    ("en_elite_brigand", "en_brigand", {
        "role": "P3-E elite: the Brigand captain. A crested iron helm with a nasal, a long blood-dark cloak, spiked pauldrons, breast and back plates, a beard, a fine red-dyed sleeve.",
        "seed": 79, "flame": None, "mask": None, 
        "colours": {"sleeve": "#6A2A24", "shirt": "#2B2522", "tunic": "#251F1C", "hose": "#2A2A28", "iron": "#6A6D70", "iron_dark": "#45484B", "cloak": "#4A1614", "crest": "#7A1E1A", "hair": "#2B2520"},
        "head": {"type": "hair", "beard": True},
        "tunic": {"hem_z": 0.68},
        "pieces": [
            {"type": "helm", "key": "iron", "brim_m": 0.0, "crown_m": 0.06, "low_u": 0.34, "crest": True, "crest_key": "crest", "size": "m"},
            {"type": "cloak", "key": "cloak", "hem_z": 0.22, "span_deg": 270, "off_top": 0.04, "off_hem": 0.17, "rag": 0.06, "cols": 20, "rows": 6, "size": "xl", "seed": 8},
            {"type": "chest", "key": "iron", "back": True, "size": "m"},
            {"type": "pauldron", "key": "iron_dark", "side": "l", "r": [0.17, 0.14, 0.08], "spike": True, "spike_key": "iron", "size": "m"},
            {"type": "pauldron", "key": "iron_dark", "side": "r", "r": [0.17, 0.14, 0.08], "spike": True, "spike_key": "iron"},
        ],
    }),
]



# ---------------------------------------------------------------------------------------------------- the Struck: plague survivors, thirty years on
STRUCK = [
    ("en_struck", None, {
        "role": "P3-E night-ambush body: a Struck, the lurcher. Gaunt and hunched, left shoulder high with a great tumour on it, goitre on the neck, right arm too long and bandaged, left shin wound in dirty linen, grey-green skin with weeping sores, rag breeches, bare feet.",
        "colours": {"linen": "#8F8A76", "growth": "#7C8458", "growth2": "#5E3A32"},
        "tunic": {"skirt_rings": 3, "skirt_cols": 24},
        "rags": {"count": 6},
        "pieces": [
            {"type": "growths", "key": "growth", "noise": 0.3, "list": [
                {"at": [0.20, 0.00, 1.55], "r": [0.095, 0.075, 0.075]}, {"at": [0.27, 0.03, 1.48], "r": [0.05, 0.045, 0.045]},
                {"at": [-0.10, 0.10, 1.40], "r": [0.06, 0.05, 0.06]}]},
            {"type": "growths", "key": "growth2", "noise": 0.4, "list": [{"at": [0.12, -0.09, 1.50], "r": [0.025, 0.02, 0.025]}, {"at": [-0.16, -0.02, 1.58], "r": [0.03, 0.03, 0.03]}]},
            {"type": "bandages", "key": "linen", "list": [
                {"axis": "x", "side": "r", "p0": 0.52, "p1": 0.70, "steps": 4, "grow": 0.010},
                {"axis": "z", "side": "l", "p0": 0.08, "p1": 0.40, "steps": 5, "grow": 0.010}]},
        ],
    }),
    ("en_struck_b", "en_struck", {
        "role": "P3-E night-ambush body: a Struck, the swollen one. A dropsy belly, spindly arms and legs, a small bald head sunk between the shoulders, yellow-grey skin, fat sores, a torn sack for a shirt.",
        "seed": 24, "armature_scale": 0.94,
        "colours": {"skin": "#8D8F66", "sleeve": "#8D8F66", "cuff": "#8D8F66", "hose": "#8D8F66", "wrap": "#8D8F66", "shoes": "#8D8F66", "hair": "#8D8F66", "tunic": "#5A4C34", "shirt": "#5A4C34", "growth": "#A09A62"},
        "head": {"type": "hair"},
        "shape": {"belly": {"push_m": 0.20, "z": 1.0}, "head_scale": 0.88, "arm_scale": 0.78, "shoulders": {"width": 1.06, "drop_m": 0.03}},
        "deform": {"hunch": {"head_fwd_m": 0.05, "upper_fwd_m": 0.03, "hump_m": 0.05, "head_pitch_deg": 10}, "shoulder_high": None, "long_arm": None,
                   "swellings": [{"centre": [0.05, -0.05, 0.02], "radius": 0.045, "push": 0.03}], "leg_scale": 0.74},
        "tunic": {"hem_z": 0.88, "belt_z": 1.15, "skirt_ragged_m": 0.12, "skirt_rings": 3, "skirt_cols": 22},
        "pieces": [
            {"type": "growths", "key": "growth", "noise": 0.3, "list": [
                {"at": [0.0, 0.15, 1.30], "r": [0.12, 0.08, 0.10]}, {"at": [-0.13, 0.12, 1.10], "r": [0.07, 0.06, 0.07]}, {"at": [0.14, 0.12, 1.18], "r": [0.06, 0.05, 0.06]}]},
        ],
    }),
    ("en_struck_c", "en_struck", {
        "role": "P3-E night-ambush body: a Struck, the long-armed one. Folded almost double, arms to the knees, head wrapped in grey linen, ribs showing, bound forearms, long yellow nails.",
        "seed": 26, "armature_scale": 0.93,
        "colours": {"skin": "#6E7A6A", "sleeve": "#6E7A6A", "cuff": "#6E7A6A", "hose": "#6E7A6A", "wrap": "#6E7A6A", "shoes": "#6E7A6A", "tunic": "#6E7A6A", "shirt": "#6E7A6A", "linen": "#8A8672", "nail": "#B4A66A"},
        "tunic": {"hem_z": 0.80, "skirt_ragged_m": 0.16},
        "deform": {"hunch": {"head_fwd_m": 0.20, "upper_fwd_m": 0.10, "hump_m": 0.09, "head_pitch_deg": 10}, "shoulder_high": {"side": "right", "raise_m": 0.05},
                   "long_arm": {"side": "both", "extra_m": 0.34}, "swellings": [], "leg_scale": 0.80},
        "shape": {"stoop_legs": {"knee_fwd_m": 0.09}, "arm_scale": 0.9},
        "pieces": [
            {"type": "headwrap", "key": "linen", "u": [0.30, 0.50, 0.70, 0.88]},
            {"type": "bandages", "key": "linen", "list": [
                {"axis": "x", "side": "l", "p0": 0.46, "p1": 0.62, "steps": 3, "grow": 0.008}, {"axis": "x", "side": "r", "p0": 0.60, "p1": 0.84, "steps": 4, "grow": 0.008}]},
            {"type": "fingers", "key": "nail", "len_m": 0.09},
        ],
    }),
    ("en_elite_struck", "en_struck", {
        "role": "P3-E elite: the Bloom, a plague lead. Huge and bent, a great swollen arm, tumours on the back and shoulders of yellow and bruise red, bound hands with long fingers, a bald head.",
        "seed": 29, "armature_scale": 1.10,
        "colours": {"skin": "#738060", "sleeve": "#738060", "cuff": "#738060", "hose": "#738060", "wrap": "#738060", "shoes": "#738060", "hair": "#738060", "tunic": "#3C3226", "shirt": "#3C3226", "growth": "#B2AA62", "growth2": "#6A2A28", "nail": "#B4A66A"},
        "shape": {"shoulders": {"width": 1.20, "drop_m": 0.02}, "arm_scale": 1.18},
        "deform": {"leg_scale": 0.9},
        "pieces": [
            {"type": "growths", "key": "growth", "noise": 0.35, "list": [
                {"at": [0.0, 0.14, 1.34], "r": [0.15, 0.10, 0.13]}, {"at": [0.18, 0.08, 1.50], "r": [0.10, 0.09, 0.09]}, {"at": [-0.19, 0.07, 1.48], "r": [0.09, 0.08, 0.09]},
                {"at": [0.10, 0.15, 1.12], "r": [0.08, 0.07, 0.08]}, {"at": [0.0, 0.10, 1.60], "r": [0.07, 0.07, 0.07]}]},
            {"type": "growths", "key": "growth2", "noise": 0.45, "list": [
                {"at": [0.0, -0.10, 1.40], "r": [0.05, 0.04, 0.05]}, {"at": [-0.14, 0.12, 1.22], "r": [0.06, 0.05, 0.06]}, {"at": [0.37, 0.0, 1.46], "r": [0.06, 0.06, 0.06]},
                {"at": [-0.40, 0.0, 1.45], "r": [0.05, 0.05, 0.05]}]},
            {"type": "fingers", "key": "nail", "len_m": 0.12},
        ],
    }),
]

# ---------------------------------------------------------------------------------------------------- Shades: man-shaped shadow
SHADE = [
    ("en_shade", None, {
        "role": "P3-E night-ambush body: a Shade, the stretched one. A third taller than a man and thin, arms to the knees, a long ragged cloak of smoke from the shoulders, tatters trailing from the forearms and hem, two red eyes in a blank face.",
        "armature_scale": 1.27,
        "deform": {"long_arm": {"side": "both", "extra_m": 0.28}, "leg_scale": 0.84},
        "shape": {"arm_scale": 0.72},
        "tatters": {"count": 40, "length_m": 0.52, "width_m": 0.07, "seed": 9},
        "pieces": [{"type": "cloak", "key": "tatter", "hem_z": 0.12, "span_deg": 310, "off_top": 0.03, "off_hem": 0.16, "rag": 0.16, "cols": 20, "rows": 5, "sway": 0.07, "size": "xl", "seed": 6}],
    }),
    ("en_shade_b", "en_shade", {
        "role": "P3-E night-ambush body: a Shade, the cowled one. Tall and crooked under a high bent black cowl, arms far too long and thin, long strips streaming from the arms, red eyes burning deep in the hood.",
        "seed": 49, "armature_scale": 1.16,
        "deform": {"hunch": {"head_fwd_m": 0.12, "upper_fwd_m": 0.07, "hump_m": 0.05, "head_pitch_deg": 10}, "long_arm": {"side": "both", "extra_m": 0.45}, "leg_scale": 0.80},
        "shape": {"arm_scale": 0.66},
        "tatters": {"count": 28, "length_m": 0.75, "width_m": 0.06, "kinds": ["arm", "arm", "hem", "shoulder"], "seed": 12},
        "pieces": [{"type": "cowl", "key": "tatter", "peak_m": 0.30, "lean_m": 0.16, "open_deg": 30, "fall_m": 0.30, "size": "l"}],
        "eyes": {"glow": True, "size_m": 0.020, "gap_m": 0.030, "slit": 0.4, "recess_m": 0.004, "colour": "#FF2A14"},
    }),
]

# ---------------------------------------------------------------------------------------------------- Demons
DEMON = [
    ("en_demon", None, {
        "role": "P3-E night-ambush body: a Demon, the brute. Half as broad again as a man and a third taller, hock-legged, a ridge of bone spikes down the back, spiked shoulders, tusks, swept horns, clawed hands, glowing red eyes.",
        "armature_scale": 1.30, "flame": None,
        "colours": {"bone": "#8C7B62", "horn": "#2A2018"},
        "shape": {"shoulders": {"width": 1.12, "drop_m": 0.0}, "digitigrade": {"back_m": 0.08, "heel_m": 0.05}, "head_scale": 1.12},
        "pieces": [
            {"type": "spines", "key": "bone", "count": 7, "len_m": 0.16},
            {"type": "pauldron", "key": "horn", "side": "l", "r": [0.15, 0.12, 0.09], "spike": True, "spike_key": "bone", "size": "m"},
            {"type": "pauldron", "key": "horn", "side": "r", "r": [0.15, 0.12, 0.09], "spike": True, "spike_key": "bone", "size": "m"},
            {"type": "tusks", "key": "bone"},
        ],
    }),
    ("en_demon_b", "en_demon", {
        "role": "P3-E night-ambush body: a Demon, the ram. Squat and enormous, a paunch, arms like tree trunks, a vast head with great curling horns, an iron collar, charcoal hide split with orange fissures.",
        "seed": 61, "armature_scale": 1.25,
        "colours": {"skin": "#352A25", "tunic": "#2A201C", "shirt": "#2A201C", "sleeve": "#352A25", "cuff": "#352A25", "hose": "#352A25", "wrap": "#352A25", "shoes": "#241B17", "iron": "#4A4744", "horn": "#3A2E24"},
        "shape": {"belly": {"push_m": 0.13, "z": 1.0}, "arm_scale": 1.30, "head_scale": 1.30, "shoulders": {"width": 1.08, "drop_m": 0.03}, "digitigrade": {"back_m": 0.05, "heel_m": 0.03}},
        "horns": {"length": 0.34, "base_r": 0.034, "out_m": 0.14, "back_m": 0.05, "curl_m": 0.24},
        "tunic": {"skirt_rings": 3, "skirt_cols": 22}, "claws": {"length": 0.07, "base_r": 0.008, "per_hand": 3},
        "paint": {"cracks": {"colour": "#A24A12", "amount": 0.9, "scale": 8, "width": 0.02, "char": 0.8}},
        "eyes": {"glow": True, "size_m": 0.024, "gap_m": 0.040, "slit": 0.4, "recess_m": -0.006, "colour": "#FF7A10"},
        "pieces": [
            {"type": "band", "key": "iron", "z": 1.55, "tilt_m": 0.0, "w": 0.06, "size": "s"},
            {"type": "pauldron", "key": "iron", "side": "l", "r": [0.17, 0.14, 0.08], "spike": True, "spike_key": "iron", "size": "m"},
            {"type": "tusks", "key": "iron"},
        ],
    }),
]

# ---------------------------------------------------------------------------------------------------- Revived: dead villagers from the graveyard
REVIVED = [
    ("en_revived", None, {
        "role": "P3-E night-ambush body: a Revived, the shrouded dead. Grey-green skin, a burial shroud over the back of the head and shoulders, long loose strips from the arms and hem, linen bands on the forearms, grave soil clinging.",
        "colours": {"linen": "#B3AD99", "soil": "#3A2C1E"},
        "pieces": [
            {"type": "cowl", "key": "linen", "peak_m": 0.0, "lean_m": 0.0, "open_deg": 110, "fall_m": 0.26, "size": "l"},
            {"type": "strips", "key": "linen", "width_m": 0.045, "anchors": [
                {"at": [0.56, 0.0, 1.40], "dir": [0.35, 0.0, -1.0], "count": 3, "len": 0.55, "spread": 0.2}, {"at": [-0.56, 0.0, 1.40], "dir": [-0.35, 0.0, -1.0], "count": 3, "len": 0.55, "spread": 0.2}]},
            {"type": "bandages", "key": "linen", "list": [
                {"axis": "x", "side": "l", "p0": 0.50, "p1": 0.64, "steps": 3, "grow": 0.008}, {"axis": "x", "side": "r", "p0": 0.52, "p1": 0.68, "steps": 3, "grow": 0.008}]},
        ],
    }),
    ("en_revived_b", "en_revived", {
        "role": "P3-E night-ambush body: a Revived, the wound one. Wrapped from the crown to the knees in a stained winding sheet, a sack-like head tied at the neck, arms bound at the wrists, only the hands and feet bare.",
        "seed": 35, "armature_scale": 1.03,
        "colours": {"linen": "#A39D88", "rope": "#4A3A28"},
        "tunic": {"hem_z": 0.62},
        "pieces": [
            {"type": "veil", "key": "linen", "hem_z": 0.30, "grow": [0.0, 0.03, 0.035, 0.07, 0.10, 0.12], "size": "xl"},
            {"type": "rope", "key": "rope", "z": 1.50, "size": "s"},
            {"type": "bandages", "key": "linen", "list": [
                {"axis": "x", "side": "l", "p0": 0.50, "p1": 0.68, "steps": 3, "grow": 0.01}, {"axis": "x", "side": "r", "p0": 0.50, "p1": 0.68, "steps": 3, "grow": 0.01}]},
        ],
    }),
    ("en_revived_c", "en_revived", {
        "role": "P3-E night-ambush body: a Revived, the gravedigger's find. A rotted workman's tunic and cap caked in soil, roots and clods hanging from the limbs, one forearm stripped to bone, jaw slack.",
        "seed": 38, "armature_scale": 1.0,
        "colours": {"tunic": "#4A3F30", "shirt": "#5A5040", "sleeve": "#4A3F30", "cuff": "#6A6552", "hose": "#3A3A32", "wrap": "#3A3A32", "shoes": "#3A3A32", "cap": "#3A2E22",
                    "root": "#2E2214", "soil": "#3B2D1F", "bone": "#A89F86"},
        "tunic": {"hem_z": 0.55, "skirt_ragged_m": 0.08, "offset_m": 0.024},
        "head": {"type": "cap"},
        "rags": None,
        "pieces": [
            {"type": "growths", "key": "soil", "noise": 0.5, "list": [
                {"at": [0.22, 0.05, 1.50], "r": [0.08, 0.07, 0.05]}, {"at": [-0.12, 0.13, 1.35], "r": [0.10, 0.06, 0.08]}, {"at": [0.0, -0.12, 0.95], "r": [0.07, 0.05, 0.06]},
                {"at": [-0.20, 0.0, 0.62], "r": [0.06, 0.06, 0.07]}]},
            {"type": "tufts", "key": "root", "width_m": 0.012, "anchors": [
                {"at": [0.22, 0.05, 1.5], "dir": [0.3, 0.0, -1.0], "count": 5, "len": 0.5, "spread": 0.5}, {"at": [-0.5, 0.0, 1.4], "dir": [-0.2, 0.0, -1.0], "count": 5, "len": 0.5, "spread": 0.5},
                {"at": [0.0, 0.0, 0.7], "dir": [0.0, 0.2, -1.0], "count": 6, "len": 0.4, "spread": 0.9}]},
            {"type": "bandages", "key": "bone", "list": [{"axis": "x", "side": "r", "p0": 0.52, "p1": 0.68, "steps": 3, "grow": -0.012, "jag": 0.4}]},
        ],
    }),
    ("en_elite_revived", "en_revived", {
        "role": "P3-E elite: the Revived priest. A rotten black cassock to the ground, a high peaked cowl, a mouldy green stole, a heavy iron cross on the chest, grey skin and grave soil.",
        "seed": 36, "armature_scale": 1.10, "rags": None,
        "colours": {"tunic": "#1E1B22", "shirt": "#1E1B22", "sleeve": "#1E1B22", "cuff": "#6C6F70", "cowlb": "#26222A", "stole": "#3C4A33", "iron": "#5A5C5E", "linen": "#26222A"},
        "tunic": {"hem_z": 0.10, "belt_z": 1.05, "skirt_ragged_m": 0.10, "offset_m": 0.022, "blouse_m": 0.03, "sleeve_offset_m": 0.03},
        "pieces": [
            {"type": "cowl", "key": "cowlb", "peak_m": 0.20, "lean_m": 0.05, "open_deg": 75, "fall_m": 0.24, "size": "l"},
            {"type": "beam", "key": "stole", "a": [0.10, -0.15, 1.50], "b": [0.10, -0.17, 0.45], "w": 0.06, "d": 0.012, "bone": "spine_02"},
            {"type": "beam", "key": "stole", "a": [-0.10, -0.15, 1.50], "b": [-0.10, -0.17, 0.45], "w": 0.06, "d": 0.012, "bone": "spine_02"},
            {"type": "cross", "key": "iron", "foot": [0.0, -0.17, 1.10], "top": [0.0, -0.17, 1.40], "arm_t": 0.70, "arm_half": 0.07, "w": 0.028, "d": 0.022, "across": [1, 0, 0], "bone": "spine_02"},
        ],
    }),
]

# ---------------------------------------------------------------------------------------------------- new night enemies for P3-F
NEW = [
    ("en_straw_man", "en_villager", {
        "role": "P3-E new night enemy: a straw man. A scarecrow of straw and sackcloth on a crude cross frame, a stuffed sack for a head with stitched dark eyes, straw sprouting from the neck, wrists, hem and ankles.",
        "seed": 83, "target_triangles": 1500,
        "colours": {"skin": "#A3904F", "tunic": "#6B5A3C", "shirt": "#6B5A3C", "sleeve": "#6B5A3C", "cuff": "#A3904F", "hose": "#A3904F", "wrap": "#8A7840", "shoes": "#8A7840", "hair": "#A3904F",
                    "belt": "#3A2C1A", "buckle": "#3A2C1A", "pouch": "#3A2C1A", "cap": "#6B5A3C", "straw": "#B8A45A", "sack": "#8A7650", "wood": "#4A3520", "dark": "#14110C", "cord": "#2A2016"},
        "head": {"type": "hair"}, "belt": {"pouch": False, "scabbard": False},
        "tunic": {"hem_z": 0.66, "skirt_ragged_m": 0.12, "offset_m": 0.02},
        "legs": {"shoe_top_z": 0.004, "wrap_top_z": 0.0, "toe_m": 0.0},
        "slim": {"torso_x": 0.86, "torso_y": 0.9, "arm": 0.7},
        "texture": {"patches": 4, "stains": 0.8, "soot": 0.2, "sweat": 0.1},
        "paint": {"dirt": {"colour": "#3A2C1A", "amount": 0.35, "up_to_z": 0.8}},
        "pieces": [
            {"type": "cross", "key": "wood", "foot": [0.0, 0.17, 0.02], "top": [0.0, 0.17, 2.02], "arm_t": 0.71, "arm_half": 0.86, "w": 0.07, "d": 0.06, "across": [1, 0, 0], "lash_key": "cord", "bone": "spine_02"},
            {"type": "sack", "key": "sack", "top_m": 0.09, "size": "m"},
            {"type": "blob", "key": "dark"} if False else {"type": "growths", "key": "dark", "noise": 0.1, "list": [
                {"at": [0.045, -0.115, 1.70], "r": [0.016, 0.008, 0.022]}, {"at": [-0.045, -0.115, 1.70], "r": [0.016, 0.008, 0.022]}, {"at": [0.0, -0.118, 1.63], "r": [0.05, 0.007, 0.007]}]},
            {"type": "tufts", "key": "straw", "width_m": 0.014, "anchors": [
                {"at": [0.0, 0.0, 1.88], "dir": [0.0, 0.1, 1.0], "count": 9, "len": 0.22, "spread": 0.9},
                {"at": [0.0, -0.02, 1.52], "dir": [0.0, -0.3, 0.6], "count": 9, "len": 0.2, "spread": 0.9},
                {"at": [0.74, 0.0, 1.43], "dir": [1.0, 0.0, 0.1], "count": 9, "len": 0.20, "spread": 0.8},
                {"at": [-0.74, 0.0, 1.43], "dir": [-1.0, 0.0, 0.1], "count": 9, "len": 0.20, "spread": 0.8},
                {"at": [0.0, -0.1, 0.70], "dir": [0.0, -0.2, -1.0], "count": 10, "len": 0.28, "spread": 0.9},
                {"at": [0.10, 0.0, 0.10], "dir": [0.1, -0.3, -0.5], "count": 6, "len": 0.20, "spread": 1.0},
                {"at": [-0.10, 0.0, 0.10], "dir": [-0.1, -0.3, -0.5], "count": 6, "len": 0.20, "spread": 1.0},
                {"at": [0.0, -0.12, 1.30], "dir": [0.0, -0.4, 0.2], "count": 6, "len": 0.14, "spread": 1.0}]},
        ],
    }),
    ("en_penitent", "en_villager", {
        "role": "P3-E new night enemy: a penitent, a hooded flagellant. Bare back and chest scored with lash marks, a rough grey hair-shirt cowl, a rope belt over a torn skirt, bare feet, a scourge of knotted cords in the right hand.",
        "seed": 85,
        "colours": {"skin": "#8A6E62", "tunic": "#8A6E62", "shirt": "#8A6E62", "sleeve": "#8A6E62", "cuff": "#8A6E62", "hose": "#3E382F", "wrap": "#3E382F", "shoes": "#8A6E62", "hair": "#2A221C", "belt": "#3A2C1A",
                    "buckle": "#3A2C1A", "pouch": "#3A2C1A", "cap": "#4A4338", "hairshirt": "#4A4338", "rope": "#6A5A3C", "cord": "#3A2A1C", "handle": "#2E2218"},
        "head": {"type": "hair"}, "belt": {"pouch": False, "scabbard": False},
        "tunic": {"hem_z": 0.62, "belt_z": 0.98, "offset_m": 0.004, "blouse_m": 0.0, "sleeve_offset_m": 0.0, "cuff_roll_m": 0.0, "skirt_ragged_m": 0.12, "skirt_key": "hairshirt"},
        "legs": {"shoe_top_z": 0.004, "wrap_top_z": 0.0, "toe_m": 0.0},
        "slim": {"torso_x": 0.84, "torso_y": 0.9, "arm": 0.8},
        "deform": {"hunch": {"head_fwd_m": 0.06, "upper_fwd_m": 0.04, "hump_m": 0.03, "head_pitch_deg": 14}},
        "paint": {"lashes": {"count": 22}, "dirt": {"colour": "#2B2218", "amount": 0.4, "up_to_z": 0.7}},
        "pieces": [
            {"type": "cowl", "key": "hairshirt", "peak_m": 0.17, "lean_m": 0.04, "open_deg": 60, "fall_m": 0.26, "size": "l"},
            {"type": "rope", "key": "rope", "z": 1.0, "size": "s"},
            {"type": "whip", "key": "handle", "cord_key": "cord", "side": "r", "len_m": 0.95},
        ],
    }),
    ("en_cross_bearer", "en_penitent", {
        "role": "P3-E new night enemy: a cross-bearer, a penitent under a huge rough-hewn cross lashed upright to the back, the foot dragging low, ropes crossing the bare chest, a black cowl.",
        "seed": 87,
        "colours": {"hairshirt": "#2E2924", "wood": "#4A3824", "rope": "#6A5A3C", "cord": "#5A4A30"},
        "deform": {"hunch": {"head_fwd_m": 0.12, "upper_fwd_m": 0.09, "hump_m": 0.0, "head_pitch_deg": 10}},
        "pieces": [
            {"type": "cowl", "key": "hairshirt", "peak_m": 0.05, "lean_m": 0.0, "open_deg": 90, "fall_m": 0.20, "size": "l"},
            {"type": "cross", "key": "wood", "foot": [0.0, 0.40, 0.03], "top": [0.0, 0.17, 2.45], "arm_t": 0.80, "arm_half": 0.58, "w": 0.12, "d": 0.08, "across": [1, 0, 0], "lash_key": "cord", "bone": "spine_02", "size": "m"},
            {"type": "band", "key": "rope", "z": 1.32, "tilt_m": 0.32, "w": 0.05, "size": "s"},
            {"type": "band", "key": "rope", "z": 1.32, "tilt_m": -0.32, "w": 0.05, "size": "s"},
            {"type": "rope", "key": "rope", "z": 1.0, "size": "s"},
        ],
    }),
    ("en_sister", "en_villager_f", {
        "role": "P3-E new night enemy: one of the three Sisters. A tall pale woman, a head taller than a man, long dark dress to the ground, a long black veil over the face and shoulders, long white hands, a sign of three iron hooks on her chest.",
        "seed": 89, "armature_scale": 1.17, "target_triangles": 1600,
        "colours": {"skin": "#B7B3B2", "tunic": "#16131A", "shirt": "#16131A", "sleeve": "#1A171E", "cuff": "#B7B3B2", "hose": "#16131A", "wrap": "#16131A", "shoes": "#16131A", "hair": "#15121A",
                    "belt": "#16131A", "buckle": "#16131A", "wimple": "#16131A", "apron": "#16131A", "veil": "#141119", "iron": "#7A6C48"},
        "head": {"type": "hair"}, "apron": None,
        "tunic": {"hem_z": 0.05, "belt_z": 1.05, "offset_m": 0.012, "skirt_ragged_m": 0.04, "skirt_flare_m": 0.08},
        "legs": {"shoe_top_z": 0.2, "wrap_top_z": 0.2, "toe_m": 0.0},
        "slim": {"torso_x": 0.9, "torso_y": 0.92, "arm": 0.78},
        "deform": {"hunch": {"head_fwd_m": 0.03, "upper_fwd_m": 0.0, "hump_m": 0.0, "head_pitch_deg": 5}},
        "pieces": [
            {"type": "veil", "key": "veil", "hem_z": 0.45, "grow": [0.0, 0.03, 0.035, 0.08, 0.12, 0.15], "size": "xl"},
            {"type": "hooks", "key": "iron", "at": [0.0, -0.13, 1.30]},
        ],
    }),
    ("en_thrall", "en_villager", {
        "role": "P3-E new night enemy: a thrall, an entranced villager. A long pale nightshirt, bare feet, ashen skin, head hanging, wrists bound with a red cord whose ends trail.",
        "seed": 91,
        "colours": {"skin": "#A59C96", "tunic": "#8E897C", "shirt": "#8E897C", "sleeve": "#8E897C", "cuff": "#8E897C", "hose": "#A59C96", "wrap": "#A59C96", "shoes": "#A59C96", "hair": "#3A322B", "cord": "#6A1E18"},
        "head": {"type": "hair"}, "belt": {"pouch": False, "scabbard": False},
        "tunic": {"hem_z": 0.30, "belt_z": 1.0, "offset_m": 0.03, "blouse_m": 0.05, "skirt_ragged_m": 0.08, "skirt_flare_m": 0.04},
        "legs": {"shoe_top_z": 0.004, "wrap_top_z": 0.0, "toe_m": 0.0},
        "slim": {"torso_x": 0.88, "torso_y": 0.92, "arm": 0.84},
        "face": {"stubble": 0.1, "brow": 0.3, "sockets": 1.0, "age": 0.3},
        "deform": {"hunch": {"head_fwd_m": 0.05, "upper_fwd_m": 0.02, "hump_m": 0.0, "head_pitch_deg": 10}},
        "shape": {"shoulders": {"width": 0.96, "drop_m": 0.04}},
        "paint": {"hollows": {"amount": 0.7}, "dirt": {"colour": "#2B2218", "amount": 0.25, "up_to_z": 0.5}},
        "pieces": [
            {"type": "tufts", "key": "cord", "width_m": 0.008, "anchors": [
                {"at": [0.70, 0.0, 1.40], "dir": [0.2, 0.0, -1.0], "count": 2, "len": 0.45, "spread": 0.12}, {"at": [-0.70, 0.0, 1.40], "dir": [-0.2, 0.0, -1.0], "count": 2, "len": 0.45, "spread": 0.12}]},
        ],
    }),
]

SPECS = STRUCK + SHADE + DEMON + BRIGAND + REVIVED + NEW

# master_skin parameters and glowing slots (eyes, flames) per body; "like" starts from another body's parameters
_LIKE = {"en_struck_b": "en_struck", "en_struck_c": "en_struck", "en_elite_struck": "en_struck", "en_shade_b": "en_shade", "en_demon_b": "en_demon",
         "en_brigand_b": "en_brigand", "en_brigand_c": "en_brigand", "en_elite_brigand": "en_brigand", "en_revived_b": "en_revived", "en_revived_c": "en_revived",
         "en_elite_revived": "en_revived", "en_straw_man": "en_villager", "en_penitent": "en_villager", "en_cross_bearer": "en_villager", "en_sister": "en_villager_f",
         "en_thrall": "en_villager"}
MATERIALS = {k: {"like": v} for k, v in _LIKE.items()}
MATERIALS["en_brigand"] = {"eyes": {"colour": "#FF8A1E", "energy": 4.5}}
MATERIALS["en_demon_b"]["eyes"] = {"colour": "#FF7A10", "energy": 4.0}
MATERIALS["en_shade_b"]["eyes"] = {"colour": "#FF2A14", "energy": 5.0}
MATERIALS["en_straw_man"]["params"] = {"wear_amount": 0.6, "sss_strength": 0.0}
MATERIALS["en_sister"]["params"] = {"wear_amount": 0.2, "sss_strength": 0.05}

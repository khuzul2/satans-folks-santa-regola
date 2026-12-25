"""What makes each night-ambush creature different (task P3-E). Read by make_enemy_recipes.py: (id, base recipe or None for in place, overrides).

Blender space: Z up, the body faces -Y (back is +Y), left is +X. Heights in metres from the soles: neck 1.56, head top about 1.82, waist 1.07, hip 0.83,
knee 0.54. Hands at rest (T-pose) are at |x| 0.77, z about 1.43. Colour keys of the base recipe plus any new key a piece names.
`paint.repaint` holds the colour that is seen; `colours` stay in the model as vertex colours (red cloak, yellow straw), so use_vertex_tint must stay off for these bodies.
"""
from __future__ import annotations

def dim(hexs: str, k: float) -> str:
    """A colour darkened by k (P3-M: the revived and the thralls must read as night shapes, albedo below 0.35)."""
    h = hexs.lstrip("#")
    return "#" + "".join("%02X" % int(int(h[i:i + 2], 16) * k) for i in (0, 2, 4))


SKIN_SORE = "#8A8F5A"
LINEN = "#A59F8B"

# ---------------------------------------------------------------------------------------------------- brigands: men of the rival village
BRIGAND = [
    ("en_brigand", None, {
        "role": "P3-E night-ambush body: a Brigand of the rival village, the hooded raider. Indigo hood and a long dark cape, ochre scarf over the face, one leather pauldron, a crossed strap, a lit torch in the left hand, oiled leather jerkin, mud to the knees.",
        "mask": None, "flame": None,          # P3-M: the torch is the mounted one (CombatActor: stick, flame particles, OmniLight), not a baked orange blob
        "colours": {"wood": "#3E2E1C", "leather": "#3A2A1B", "cloak": "#232C38", "hatc": "#2A2A2E", "shieldw": "#4A3A26", "shieldr": "#5A5E62"},
        "pieces": [
            {"type": "cloak", "key": "cloak", "hem_z": 0.50, "span_deg": 250, "off_top": 0.035, "off_hem": 0.14, "rag": 0.07, "size": "l", "seed": 3},
            {"type": "hat", "key": "hatc", "brim_m": 0.16, "tilt_back_deg": 22, "crown_m": 0.07, "size": "m"},
            {"type": "scarf", "key": "scarf", "ragged": True, "size": "m"},
            {"type": "shield", "key": "shieldw", "rim_key": "shieldr", "side": "l", "r_m": 0.21, "size": "m"},
            {"type": "pauldron", "key": "leather", "side": "r", "r": [0.14, 0.12, 0.065], "size": "s"},
            {"type": "band", "key": "belt", "z": 1.30, "tilt_m": 0.30, "w": 0.06, "size": "s"},
        ],
    }),
    ("en_brigand_b", "en_brigand", {
        "role": "P3-E night-ambush body: a Brigand, the iron-capped axeman. Rust-red wool sleeves, kettle helm, scavenged breastplate, one huge iron pauldron and a small leather one, a beard, an axe strapped across the back.",
        "seed": 74, "flame": None, "mask": None,
        "head_target_triangles": None, "day_tones": {"scarf": 1.6, "hair": 1.27},
        "colours": {"scarf": "#A8905A", "sleeve": "#6A3A2A", "shirt": "#5C4A38", "tunic": "#2A2622", "hose": "#3A3A32", "iron": "#5A5D60", "iron_dark": "#3A3C3F", "wood": "#4A3622", "hair": "#2B2520"},
        "head": {"type": "hair", "beard": True},
        "pieces": [
            {"type": "helm", "key": "iron", "brim_m": 0.035, "crown_m": 0.05, "above_eyes_m": 0.032, "nasal": False, "size": "m"},
            {"type": "chest", "key": "iron_dark", "back": True, "size": "m"},
            {"type": "pauldron", "key": "iron", "side": "l", "r": [0.19, 0.15, 0.085], "roll_deg": -30, "spike": True, "spike_key": "iron_dark", "size": "m"},
            {"type": "pauldron", "key": "leather", "side": "r", "r": [0.12, 0.10, 0.055], "size": "s"},
            {"type": "axe", "key": "wood", "blade_key": "iron", "at": [0.0, 0.17, 1.10], "dir": [0.55, 0.0, 1.0], "len_m": 0.95, "size": "s"},
            {"type": "shield", "key": "wood", "rim_key": "iron", "side": "l", "r_m": 0.20, "size": "m"},
        ],
    }),
    ("en_brigand_c", "en_brigand", {
        "role": "P3-E night-ambush body: a Brigand, the hooded archer. A tall pointed forest-green cowl over the indigo hood, ochre scarf, bow across the back and a quiver, a bandolier strap, leather vambrace.",
        "seed": 77, "flame": None, "mask": None,
        # P3-56: whole fingers welded on after the clothes. The target is the one the body ends at, the patch places come from its bake report: so nothing but the hands moves
        "target_triangles": 1286, "blunt_fingers": "welded", "head_target_triangles": None, "wrist_hold_m": None, "texture": {"patch_spots": [[648, 615], [877, 968]]},
        "day_tones": {"scarf": 1.6, "cowlg": 1.2},
        "colours": {"scarf": "#A8905A", "sleeve": "#3E4A3A", "shirt": "#3A3F36", "hood": "#2E3A2C", "cowlg": "#2A3526", "wood": "#4A3622", "fletch": "#B8B0A0", "leather": "#3A2A1B"},
        "pieces": [
            {"type": "cowl", "key": "cowlg", "peak_m": 0.16, "lean_m": 0.07, "open_deg": 100, "fall_m": 0.20, "size": "l"},
            {"type": "scarf", "key": "scarf", "size": "m"},
            {"type": "cloak", "key": "cowlg", "hem_z": 0.78, "span_deg": 160, "off_top": 0.03, "off_hem": 0.07, "rag": 0.05, "cols": 12, "size": "l", "seed": 5},
            {"type": "bow", "key": "wood", "cord_key": "fletch", "at": [0.02, 0.17, 1.16], "len_m": 1.15, "tilt_deg": 25},
            {"type": "quiver", "key": "leather", "fletch_key": "fletch", "at": [-0.09, 0.18, 1.22]},
            {"type": "band", "key": "belt", "z": 1.30, "tilt_m": -0.28, "w": 0.055, "size": "s"},
        ],
    }),
    ("en_elite_brigand", "en_brigand", {
        "role": "P3-E elite: the Brigand captain. A round close hood with two eye holes, a long ash-pale cloak with worn edges, spiked pauldrons, breast and back plates, grey sleeves.",
        "seed": 79, "flame": None, "mask": None,
        # P3-56: as en_brigand_c
        "target_triangles": 1060, "blunt_fingers": "welded", "head_target_triangles": None, "wrist_hold_m": None, "texture": {"patch_spots": [[658, 125], [920, 458]]},
        "day_tones": None,
        "colours": {"scarf": "#A8905A", "sleeve": "#6A2A24", "shirt": "#2B2522", "tunic": "#251F1C", "hose": "#2A2A28", "iron": "#6A6D70", "iron_dark": "#45484B", "cloak": "#4A1614", "crest": "#7A1E1A", "hoodc": "#33201C", "hair": "#2B2520"},
        "head": {"type": "hair", "beard": True},
        "tunic": {"hem_z": 0.68},
        "pieces": [
            {"type": "eyehood", "key": "hoodc", "fall_m": 0.13, "size": "l"},           # decided 2026-12-22: a round close hood with eye holes, no helm
            {"type": "cloak", "key": "cloak", "hem_z": 0.60, "span_deg": 200, "off_top": 0.04, "off_hem": 0.12, "rag": 0.06, "cols": 16, "rows": 5, "size": "l", "seed": 8},
            {"type": "chest", "key": "iron", "back": True, "size": "s"},
            {"type": "pauldron", "key": "iron_dark", "side": "l", "r": [0.17, 0.14, 0.08], "spike": True, "spike_key": "iron", "size": "s"},
            {"type": "pauldron", "key": "iron_dark", "side": "r", "r": [0.17, 0.14, 0.08], "spike": True, "spike_key": "iron"},
        ],
    }),
]



# ---------------------------------------------------------------------------------------------------- the Struck: plague survivors, thirty years on
STRUCK = [
    ("en_struck", None, {
        "role": "P3-E night-ambush body: a Struck, the lurcher. Gaunt and hunched, left shoulder high with a great tumour on it, goitre on the neck, right arm too long and bandaged, left shin wound in dirty linen, grey-green skin with weeping sores, rag breeches, bare feet.",
        "colours": {"linen": "#8F8A76", "growth": "#7C8458", "growth2": "#5E3A32"},
        "deform": {"hunch": {"head_fwd_m": 0.16, "upper_fwd_m": 0.08, "hump_m": 0.06, "head_pitch_deg": 14}},      # P3-M: hunched forward 25 degrees, the clips bend it further
        "shape": {"stoop_legs": {"knee_fwd_m": 0.08}},
        "tunic": {"skirt_rings": 3, "skirt_cols": 24},
        "rags": {"count": 6},
        "pieces": [
            {"type": "growths", "key": "growth", "noise": 0.3, "list": [
                {"at": [0.20, 0.00, 1.55], "r": [0.095, 0.075, 0.075]}, {"at": [0.27, 0.03, 1.48], "r": [0.05, 0.045, 0.045]},
                {"at": [-0.10, 0.10, 1.40], "r": [0.06, 0.05, 0.06]}]},
            {"type": "growths", "key": "growth2", "noise": 0.4, "list": [{"at": [0.12, -0.09, 1.50], "r": [0.025, 0.02, 0.025]}, {"at": [-0.17, -0.02, 1.49], "r": [0.03, 0.03, 0.03]}]},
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
        "seed": 29, "armature_scale": 1.12,
        "colours": {"skin": "#738060", "sleeve": "#738060", "cuff": "#738060", "hose": "#738060", "wrap": "#738060", "shoes": "#738060", "hair": "#738060", "tunic": "#3C3226", "shirt": "#3C3226", "growth": "#B2AA62", "growth2": "#6A2A28", "nail": "#B4A66A", "yokew": "#3E2E1C", "chain": "#4A4C4E"},
        "shape": {"shoulders": {"width": 1.34, "drop_m": 0.02}, "arm_scale": 1.18},
        "deform": {"leg_scale": 0.9, "hunch": {"head_fwd_m": 0.13, "upper_fwd_m": 0.06, "hump_m": 0.05, "head_pitch_deg": 12}},
        "pieces": [
            {"type": "growths", "key": "growth", "noise": 0.35, "list": [
                {"at": [0.0, 0.14, 1.34], "r": [0.15, 0.10, 0.13]}, {"at": [0.18, 0.08, 1.50], "r": [0.10, 0.09, 0.09]}, {"at": [-0.19, 0.07, 1.48], "r": [0.09, 0.08, 0.09]},
                {"at": [0.10, 0.15, 1.12], "r": [0.08, 0.07, 0.08]}, {"at": [0.0, 0.10, 1.60], "r": [0.07, 0.07, 0.07]}]},
            {"type": "growths", "key": "growth2", "noise": 0.45, "list": [
                {"at": [0.0, -0.10, 1.40], "r": [0.05, 0.04, 0.05]}, {"at": [-0.14, 0.12, 1.22], "r": [0.06, 0.05, 0.06]}, {"at": [0.37, 0.0, 1.46], "r": [0.06, 0.06, 0.06]},
                {"at": [-0.40, 0.0, 1.45], "r": [0.05, 0.05, 0.05]}]},
            {"type": "fingers", "key": "nail", "len_m": 0.12},
            {"type": "yoke", "key": "yokew", "chain_key": "chain", "half_m": 0.40, "hang_z": 0.78, "size": "m"},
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
        "colours": {"bone": "#8C7B62", "horn": "#2A2018", "hair": "#401F1A"},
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
        "colours": {"skin": "#352A25", "hair": "#352A25", "tunic": "#2A201C", "shirt": "#2A201C", "sleeve": "#352A25", "cuff": "#352A25", "hose": "#352A25", "wrap": "#352A25", "shoes": "#241B17", "iron": "#4A4744", "horn": "#3A2E24"},
        "shape": {"belly": {"push_m": 0.13, "z": 1.0}, "arm_scale": 1.30, "head_scale": 1.30, "shoulders": {"width": 1.08, "drop_m": 0.03}, "digitigrade": {"back_m": 0.05, "heel_m": 0.03}},
        "horns": {"length": 0.34, "base_r": 0.034, "out_m": 0.14, "back_m": 0.05, "curl_m": 0.24},
        "tunic": {"skirt_rings": 3, "skirt_cols": 22}, "claws": {"length": 0.07, "base_r": 0.008, "per_hand": 3},
        "paint": {"cracks": {"colour": "#A24A12", "amount": 0.9, "scale": 8, "width": 0.02, "char": 0.8}},
        "eyes": {"glow": True, "size_m": 0.024, "gap_m": 0.040, "slit": 0.4, "recess_m": -0.009, "colour": "#FF7A10"},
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
        "role": "P3-E night-ambush body: a Revived, the shrouded dead. Grey-green skin, a ragged burial shroud over the back of the head and shoulders and down to the shins, solid bone and rust splinters hanging from the forearms, linen bands on the forearms, grave soil clinging. P3-M: dark (albedo below 0.35) so it reads as a night shape.",
        "colours": {"skin": dim("#76858B", 0.60), "sleeve": dim("#76858B", 0.60), "cuff": dim("#76858B", 0.60), "hose": dim("#76858B", 0.60), "wrap": dim("#76858B", 0.60),
                    "shoes": dim("#76858B", 0.60), "hair": "#2A3438", "tunic": dim("#B3AD99", 0.52), "shirt": dim("#B3AD99", 0.52), "tatter": dim("#A59F8B", 0.50),
                    "linen": dim("#B3AD99", 0.52), "soil": "#2C2218", "bone": "#7A7260", "rust": "#5A3420"},
        "pieces": [
            {"type": "cowl", "key": "linen", "peak_m": 0.0, "lean_m": 0.0, "open_deg": 110, "fall_m": 0.26, "size": "l"},
            {"type": "cloak", "key": "linen", "hem_z": 0.40, "span_deg": 290, "off_top": 0.035, "off_hem": 0.13, "rag": 0.15, "cols": 12, "rows": 4, "sway": 0.06, "size": "xl", "seed": 11},
            {"type": "bandages", "key": "linen", "list": [
                {"axis": "x", "side": "l", "p0": 0.50, "p1": 0.64, "steps": 3, "grow": 0.008}, {"axis": "x", "side": "r", "p0": 0.52, "p1": 0.68, "steps": 3, "grow": 0.008}]},
        ],
    }),
    ("en_revived_b", "en_revived", {
        "role": "P3-E night-ambush body: a Revived, the wound one. Wrapped from the crown to the knees in a stained winding sheet, a sack-like head tied at the neck, arms bound at the wrists, only the hands and feet bare.",
        "seed": 35, "armature_scale": 1.03,
        "colours": {"linen": dim("#A39D88", 0.52), "rope": "#3A2C1E"},
        "tunic": {"hem_z": 0.62},
        "pieces": [
            {"type": "veil", "key": "linen", "hem_z": 0.30, "from_neck": True, "grow": [0.0, 0.03, 0.030, 0.07, 0.10, 0.12], "size": "xl"},
            {"type": "jawtie", "key": "linen", "size": "m"},
            {"type": "rope", "key": "rope", "z": 1.50, "size": "s"},
            {"type": "bandages", "key": "linen", "list": [
                {"axis": "x", "side": "l", "p0": 0.50, "p1": 0.68, "steps": 3, "grow": 0.01}, {"axis": "x", "side": "r", "p0": 0.50, "p1": 0.68, "steps": 3, "grow": 0.01}]},
        ],
    }),
    ("en_revived_c", "en_revived", {
        "role": "P3-E night-ambush body: a Revived, the gravedigger's find. A rotted workman's tunic and cap caked in soil, clods of soil and thin roots clinging to the cloth, one forearm stripped to bone, jaw slack.",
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
            {"type": "roots", "key": "root", "list": [             # they lie on cloth and arm: never spikes
                {"at": [0.19, -0.06, 1.46], "dir": [-0.3, 0.0, -1.0], "count": 2, "len": 0.20}, {"at": [0.24, 0.08, 1.45], "dir": [1.0, 0.0, -0.1], "count": 1, "len": 0.18},
                {"at": [-0.12, 0.14, 1.30], "dir": [0.2, 0.0, -1.0], "count": 2, "len": 0.22}, {"at": [0.0, -0.16, 0.92], "dir": [0.1, 0.0, -1.0], "count": 2, "len": 0.20}]},
            {"type": "bandages", "key": "bone", "list": [{"axis": "x", "side": "r", "p0": 0.52, "p1": 0.68, "steps": 3, "grow": -0.012, "jag": 0.14}]},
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
# they start from a villager's recipe but not from what was tuned for that villager's own build and bake (a None deletes the key)
_UNTUNED = {"day_tones": None, "blunt_fingers": None, "under_skirt_pays": None}
_NO_SPOTS = {"patch_spots": None}

NEW = [
    ("en_straw_man", "en_villager", {
        "lined": ["sack"], **_UNTUNED,
        "role": "P3-E new night enemy: a straw man. A scarecrow of straw and sackcloth on a crude cross frame, a stuffed sack for a head with stitched dark eyes, straw sprouting from the neck, wrists, hem and ankles.",
        "seed": 83, "target_triangles": 1500,
        "colours": {"skin": "#A3904F", "tunic": "#6B5A3C", "shirt": "#6B5A3C", "sleeve": "#6B5A3C", "cuff": "#A3904F", "hose": "#A3904F", "wrap": "#8A7840", "shoes": "#8A7840", "hair": "#A3904F",
                    "belt": "#3A2C1A", "buckle": "#3A2C1A", "pouch": "#3A2C1A", "cap": "#6B5A3C", "straw": "#B8A45A", "sack": "#8A7650", "wood": "#4A3520", "dark": "#14110C", "cord": "#2A2016"},
        "head": {"type": "hair"}, "belt": {"pouch": False, "scabbard": False},
        "tunic": {"hem_z": 0.66, "skirt_ragged_m": 0.12, "offset_m": 0.02},
        "legs": {"shoe_top_z": 0.004, "wrap_top_z": 0.0, "toe_m": 0.0},
        "slim": {"torso_x": 0.86, "torso_y": 0.9, "arm": 0.7},
        "texture": {"patches": 4, "stains": 0.8, "soot": 0.2, "sweat": 0.1, **_NO_SPOTS},
        "paint": {"dirt": {"colour": "#3A2C1A", "amount": 0.35, "up_to_z": 0.8},
                  "grey": True, "lid": "#808080", "stalks": 0.015, "repaint": {"straw": "#C4C4C4", **dict.fromkeys(("skin", "cuff", "hose", "hair"), "#A8A8A8")}},      # VIS-23: straw without yellow, told by light stalks and dark gaps
        "pieces": [
            {"type": "cross", "key": "wood", "foot": [0.0, 0.17, 0.02], "top": [0.0, 0.17, 2.02], "arm_t": 0.71, "arm_half": 0.86, "w": 0.07, "d": 0.06, "across": [1, 0, 0], "lash_key": "cord", "bone": "spine_02"},
            {"type": "eyehood", "key": "sack", "fall_m": 0.10, "size": "l"},
            {"type": "stitches", "key": "dark", "size": "s"},
            {"type": "tufts", "key": "straw", "width_m": 0.014, "anchors": [
                {"at": [0.0, 0.01, 1.835], "dir": [0.0, 0.1, 1.0], "count": 9, "len": 0.22, "spread": 0.9},
                {"at": [0.0, -0.02, 1.52], "dir": [0.0, -0.3, 0.6], "count": 9, "len": 0.2, "spread": 0.9},
                {"at": [0.74, 0.0, 1.43], "dir": [1.0, 0.0, 0.1], "count": 9, "len": 0.20, "spread": 0.8},
                {"at": [-0.74, 0.0, 1.43], "dir": [-1.0, 0.0, 0.1], "count": 9, "len": 0.20, "spread": 0.8},
                {"at": [0.0, -0.1, 0.70], "dir": [0.0, -0.2, -1.0], "count": 10, "len": 0.28, "spread": 0.9, "bones": {"pelvis": 0.2, "thigh_l": 0.4, "thigh_r": 0.4}},
                {"at": [0.10, 0.0, 0.10], "dir": [0.1, -0.3, -0.5], "count": 6, "len": 0.20, "spread": 1.0, "bones": {"calf_l": 1.0}},
                {"at": [-0.10, 0.0, 0.10], "dir": [-0.1, -0.3, -0.5], "count": 6, "len": 0.20, "spread": 1.0, "bones": {"calf_r": 1.0}},
                {"at": [0.0, -0.12, 1.30], "dir": [0.0, -0.4, 0.2], "count": 6, "len": 0.14, "spread": 1.0}]},
        ],
    }),
    ("en_penitent", "en_villager", {
        "role": "P3-E new night enemy: a penitent, a hooded flagellant. Bare back and chest scored with lash marks, a rough grey hair-shirt cowl, a rope belt over a torn skirt, bare feet, a scourge of knotted cords in the right hand.",
        "seed": 85, "target_triangles": 2000, **_UNTUNED, "texture": _NO_SPOTS,
        "colours": {"skin": "#8A6E62", "tunic": "#8A6E62", "shirt": "#8A6E62", "sleeve": "#8A6E62", "cuff": "#8A6E62", "hose": "#3E382F", "wrap": "#3E382F", "shoes": "#8A6E62", "hair": "#2A221C", "belt": "#3A2C1A",
                    "buckle": "#3A2C1A", "pouch": "#3A2C1A", "cap": "#4A4338", "hairshirt": "#4A4338", "rope": "#6A5A3C", "cord": "#4A4C4E", "handle": "#2E2218", "iron": "#4E5052"},
        "head": {"type": "hair"}, "belt": {"pouch": False, "scabbard": False},
        "tunic": {"hem_z": 0.62, "belt_z": 0.98, "offset_m": 0.004, "blouse_m": 0.0, "sleeve_offset_m": 0.0, "cuff_roll_m": 0.0, "skirt_ragged_m": 0.12, "skirt_key": "hairshirt", "skirt_rings": 3, "skirt_cols": 22},
        "legs": {"shoe_top_z": 0.004, "wrap_top_z": 0.0, "toe_m": 0.0},
        "slim": {"torso_x": 1.06, "torso_y": 1.06, "arm": 1.0},                    # P3-M: a heavier, broad man (the villagers are lean)
        "armature_scale": 1.05,
        "shape": {"shoulders": {"width": 1.14, "drop_m": 0.01}, "belly": {"push_m": 0.07, "z": 1.0}, "arm_scale": 1.1},
        "head": {"type": "hair", "beard": True},
        "deform": {"hunch": {"head_fwd_m": 0.10, "upper_fwd_m": 0.06, "hump_m": 0.05, "head_pitch_deg": 14}},
        "paint": {"lashes": {"count": 22}, "dirt": {"colour": "#2B2218", "amount": 0.4, "up_to_z": 0.7}},
        "pieces": [
            {"type": "cowl", "key": "hairshirt", "peak_m": 0.10, "lean_m": 0.04, "open_deg": 80, "fall_m": 0.26, "cols": 9, "size": "l"},
            {"type": "rope", "key": "rope", "z": 1.0, "size": "s"},
            {"type": "flail", "key": "handle", "cord_key": "cord", "ball_key": "iron", "side": "r", "haft_m": 0.34, "size": "s"},
        ],
    }),
    ("en_cross_bearer", "en_penitent", {
        "role": "P3-E new night enemy: a cross-bearer, a penitent under a huge rough-hewn cross lashed upright to the back, the foot dragging low, ropes crossing the bare chest, a black cowl.",
        "seed": 87, "target_triangles": 2150, "shape": None, "head": {"type": "hair", "beard": None}, "slim": {"torso_x": 0.84, "torso_y": 0.9, "arm": 0.8}, "armature_scale": None,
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
        "seed": 89, "armature_scale": 1.17, "target_triangles": 1600, **_UNTUNED, "texture": _NO_SPOTS,
        "colours": {"skin": "#B7B3B2", "tunic": "#16131A", "shirt": "#16131A", "sleeve": "#1A171E", "cuff": "#B7B3B2", "hose": "#16131A", "wrap": "#16131A", "shoes": "#16131A", "hair": "#15121A",
                    "belt": "#16131A", "buckle": "#16131A", "wimple": "#16131A", "apron": "#16131A", "veil": "#141119", "iron": "#7A6C48"},
        "head": {"type": "hair"}, "apron": None,
        "tunic": {"hem_z": 0.05, "belt_z": 1.05, "offset_m": 0.012, "skirt_ragged_m": 0.04, "skirt_flare_m": 0.08},
        "legs": {"shoe_top_z": 0.2, "wrap_top_z": 0.2, "toe_m": 0.0},
        "slim": {"torso_x": 0.9, "torso_y": 0.92, "arm": 0.78},
        "deform": {"hunch": {"head_fwd_m": 0.03, "upper_fwd_m": 0.0, "hump_m": 0.0, "head_pitch_deg": 5}},
        "pieces": [
            {"type": "cowl", "key": "veil", "peak_m": 0.03, "lean_m": 0.02, "open_deg": 115, "fall_m": 0.24, "size": "l"},
            {"type": "veil", "key": "veil", "hem_z": 0.45, "from_neck": True, "grow": [0.0, 0.03, 0.020, 0.07, 0.12, 0.15], "size": "xl"},
            {"type": "hooks", "key": "iron", "at": [0.0, -0.13, 1.30]},
        ],
    }),
    ("en_thrall", "en_villager", {
        "role": "P3-E new night enemy: a thrall, an entranced villager. A long pale nightshirt, bare feet, ashen skin, head hanging, wrists bound with a grey cord whose ends hang down.",
        "seed": 91, "target_triangles": 2150, **_UNTUNED, "texture": _NO_SPOTS,
        "colours": {"skin": dim("#A59C96", 0.56), "tunic": dim("#8E897C", 0.55), "shirt": dim("#8E897C", 0.55), "sleeve": dim("#8E897C", 0.55), "cuff": dim("#8E897C", 0.55), "hose": dim("#A59C96", 0.56),
                    "wrap": dim("#A59C96", 0.56), "shoes": dim("#A59C96", 0.56), "hair": "#2A241E", "cord": "#6E6A62"},
        "head": {"type": "hair"}, "belt": {"pouch": False, "scabbard": False},
        "tunic": {"hem_z": 0.30, "belt_z": 1.0, "offset_m": 0.03, "blouse_m": 0.05, "skirt_ragged_m": 0.08, "skirt_flare_m": 0.04},
        "legs": {"shoe_top_z": 0.004, "wrap_top_z": 0.0, "toe_m": 0.0},
        "slim": {"torso_x": 0.88, "torso_y": 0.92, "arm": 0.84},
        "face": {"stubble": 0.1, "brow": 0.3, "sockets": 1.0, "age": 0.3},
        "deform": {"hunch": {"head_fwd_m": 0.05, "upper_fwd_m": 0.02, "hump_m": 0.0, "head_pitch_deg": 10}},
        "shape": {"shoulders": {"width": 0.96, "drop_m": 0.04}},
        "paint": {"hollows": {"amount": 0.7}, "dirt": {"colour": "#2B2218", "amount": 0.25, "up_to_z": 0.5}},
        "pieces": [
            {"type": "bandages", "key": "cord", "list": [
                {"axis": "x", "side": "l", "p0": 0.62, "p1": 0.70, "steps": 2, "grow": 0.009, "jag": 0.03}, {"axis": "x", "side": "r", "p0": 0.62, "p1": 0.70, "steps": 2, "grow": 0.009, "jag": 0.03}]},
            {"type": "roots", "key": "cord", "r_m": 0.0065, "taper": 0.1, "steps": 4, "list": [             # one loose end on each hand, laid on the skin; 4 steps: with 5 the whole body went over its budget, was made coarser and got another face
                {"at": [0.69, -0.01, 1.46], "dir": [1.0, -0.15, 0.0], "count": 1, "len": 0.12, "spread_m": 0.0}, {"at": [-0.69, -0.01, 1.46], "dir": [-1.0, -0.15, 0.0], "count": 1, "len": 0.12, "spread_m": 0.0}]},
        ],
    }),
]

SPECS = STRUCK + SHADE + DEMON + BRIGAND + REVIVED + NEW

# master_skin parameters and glowing slots (eyes, flames) per body; "like" starts from another body's parameters, "params" lie over them (a None deletes one)
_LIKE = {"en_struck_b": "en_struck", "en_struck_c": "en_struck", "en_elite_struck": "en_struck", "en_shade_b": "en_shade", "en_demon_b": "en_demon",
         "en_brigand_b": "en_brigand", "en_brigand_c": "en_brigand", "en_elite_brigand": "en_brigand", "en_revived_b": "en_revived", "en_revived_c": "en_revived",
         "en_elite_revived": "en_revived", "en_straw_man": "en_villager", "en_penitent": "en_villager", "en_cross_bearer": "en_villager", "en_sister": "en_villager_f",
         "en_thrall": "en_villager"}
MATERIALS = {k: {"like": v} for k, v in _LIKE.items()}
MATERIALS["en_demon_b"]["eyes"] = {"colour": "#FF7A10", "energy": 4.0}
MATERIALS["en_shade_b"]["eyes"] = {"colour": "#FF2A14", "energy": 5.0}
MATERIALS["en_straw_man"]["params"] = {"wear_amount": 0.6, "sss_strength": 0.0, "day_cloth_gain": None}
MATERIALS["en_sister"]["params"] = {"wear_amount": 0.2, "sss_strength": 0.05, "day_warmth": 0.25, "day_cloth_gain": 0.65, "day_skin_gain": 1.0}
# VIS-29: how bright the cloth is by day, where a body differs from the one it is "like"
for _cid, _gain in {"en_penitent": 0.6, "en_brigand_b": 0.75, "en_struck_b": 0.6, "en_elite_struck": 0.55, "en_revived_b": 0.42, "en_revived_c": 0.48,
                    "en_elite_revived": 0.3}.items():
    MATERIALS[_cid].setdefault("params", {})["day_cloth_gain"] = _gain

# ---------------------------------------------------------------------------------------------------- faces: one clear deformity each (face_forms.py)
# Every human has something wrong with the face, seen up close and not from across the square. "freak" and "gaze" are replaced as a whole, never merged.
FACES = {
    "en_villager": {"freak": {"drop_m": [0.007, 0.0], "jaw": [0.005, 0.0, 0.004], "nose": [0.004, 0.004, 0.003, 0.15]},
                    "gaze": {"r": [0.0135, 0.0125], "lid": [6, 30], "iris": "#6B6448"}, "face": {"mouth_skew": 0.10}},
    "en_villager_b": {"freak": {"jaw": [0.0, 0.016, 0.004], "brow_m": 0.004, "narrow": 1.05},
                      "gaze": {"r": [0.0115, 0.0115], "lid": [22, 22], "iris": "#4A5A60"}},
    "en_villager_c": {"freak": {"gap_m": 0.009, "nose": [0.0, -0.008, 0.0, 0.45], "tall": 0.92, "narrow": 1.05},
                      "gaze": {"r": [0.0135, 0.0135], "lid": [30, 30], "iris": "#5E6A5C", "look": [0.0, 0.0]}},
    "en_villager_f": {"freak": {"long": 1.20, "narrow": 0.90, "tall": 1.10, "nose": [0.0, 0.004, 0.006, -0.10]},
                      "gaze": {"r": [0.0130, 0.0130], "lid": [34, 34], "iris": "#7A8488", "iris_k": 0.36}},
    "en_villager_f_b": {"freak": {"gap_m": -0.006, "cheek_m": 0.005},
                        "gaze": {"r": [0.0130, 0.0130], "lid": [36, 36], "iris": "#5A4A34"}, "face": {"mouth_w": 1.55, "grin": 1.0}},
    "en_watchman": {"freak": {"brow_m": 0.009, "nose": [-0.008, 0.0, 0.002, 0.25], "jaw": [0.0, 0.005, 0.0], "narrow": 1.04},
                    "gaze": {"r": [0.0110, 0.0130], "lid": [4, 24], "iris": "#4E5A66"}},
    "en_brigand": {"freak": {"drop_m": [0.0, 0.005], "brow_m": 0.004}, "gaze": {"r": [0.0165, 0.0120], "lid": [44, 14], "iris": "#76704A", "look": [0.12, 0.0]}},
    "en_brigand_b": {"freak": {"jaw": [0.0, 0.008, 0.006], "cheek_m": 0.004}, "gaze": {"r": [0.0125, 0.0125], "lid": [36, 36], "iris": "#5A6468", "iris_k": 0.34}, "face": {"mouth_w": 1.6, "grin": 1.4}},
    "en_brigand_c": {"freak": {"narrow": 0.90, "cheek_m": 0.010, "long": 1.10}, "gaze": {"r": [0.0130, 0.0130], "lid": [26, 40], "iris": "#4E5A48", "blind": "r"}},
    "en_elite_brigand": {"freak": {"brow_m": 0.005}, "gaze": {"r": [0.0140, 0.0140], "lid": [40, 40], "iris": "#8A8F92", "iris_k": 0.36, "out": 0.9}},
    "en_cross_bearer": {"freak": {"long": 1.18, "narrow": 0.90, "cheek_m": 0.010}, "gaze": {"r": [0.0130, 0.0130], "lid": [40, 40], "iris": "#6A6A5A", "look": [0.0, 0.42]}, "face": {"mouth_w": 0.8}},
    "en_penitent": {"freak": {"drop_m": [0.0, 0.010], "jaw": [-0.008, 0.0, 0.004], "nose": [-0.005, 0.0, 0.004, 0.2], "skull_dx": 0.010},
                    "gaze": {"r": [0.0130, 0.0145], "lid": [16, 40], "iris": "#5E5A3E"}, "face": {"mouth_skew": -0.16}},
    "en_thrall": {"freak": {"narrow": 0.94, "tall": 1.06, "cheek_m": 0.006}, "gaze": {"r": [0.0160, 0.0160], "lid": [50, 50], "low": -46, "iris": "#8A9094", "iris_k": 0.30, "pupil": 0.30},
                  "face": {"mouth_w": 0.6}},
    "en_sister": {"freak": {"long": 1.22, "narrow": 0.88, "tall": 1.10}, "gaze": {"r": [0.0150, 0.0150], "lid": [44, 44], "iris": "#2A2626", "iris_k": 0.50, "pupil": 0.9}, "face": {"mouth_w": 1.3, "brow": 0.0}},
    "en_straw_man": {"freak": None, "gaze": {"r": [0.0165, 0.0150], "lid": [60, 60], "low": -60, "iris": "#6B6448", "iris_k": 0.34, "out": 0.95}},
    "en_revived": {"freak": {"cheek_m": 0.010, "jaw": [0.006, 0.0, 0.008], "nose": [0.0, -0.008, 0.0, 0.1]}, "gaze": {"r": [0.0125, 0.0125], "lid": [10, 26], "iris": "#8A9094", "blind": "lr"}},
    "en_revived_b": {"freak": {"cheek_m": 0.012, "jaw": [0.0, 0.0, 0.016], "nose": [0.0, -0.010, 0.0, 0.0]}, "gaze": {"r": [0.0130, 0.0130], "lid": [34, 34], "iris": "#8A9094", "blind": "lr"},
                     "face": {"mouth_w": 0.9}},
    "en_revived_c": {"freak": {"cheek_m": 0.010, "jaw": [-0.012, 0.0, 0.014]}, "gaze": {"r": [0.0130, 0.0130], "lid": [30, 0], "iris": "#8A9094", "blind": "l"}, "face": {"mouth_skew": 0.2}},
    "en_elite_revived": {"freak": {"cheek_m": 0.010, "narrow": 0.92, "long": 1.10}, "gaze": {"r": [0.0130, 0.0130], "lid": [20, 20], "iris": "#8A9094", "blind": "lr"}},
    "en_struck": {"freak": {"drop_m": [0.006, 0.0]}, "gaze": {"r": [0.0130, 0.0130], "lid": [10, 26], "iris": "#7A7A40"}},
    "en_struck_b": {"freak": {"cheek_m": -0.006}, "gaze": {"r": [0.0125, 0.0125], "lid": [16, 24], "iris": "#7A7A40"}},
    "en_struck_c": {"freak": {"cheek_m": 0.008}, "gaze": {"r": [0.0130, 0.0130], "lid": [30, 30], "iris": "#7A7A40"}},
    "en_elite_struck": {"freak": {"brow_m": 0.006, "drop_m": [0.0, 0.006]}, "gaze": {"r": [0.0125, 0.0140], "lid": [14, 34], "iris": "#8A8A40"}},
    "en_demon": {"freak": {"brow_m": 0.010, "jaw": [0.0, 0.012, 0.006]}, "face": {"brow": 0.0}},
    "en_demon_b": {"freak": {"brow_m": 0.010, "jaw": [0.0, 0.016, 0.004], "nose": [0.0, 0.0, 0.0, 0.5]}, "face": {"brow": 0.0}},
}

# a rolled neckline in the named cloth for everyone whose neck is bare (face_forms.collar)
COLLARS = {"en_villager": "shirt", "en_villager_c": "shirt", "en_villager_f_b": "shirt", "en_thrall": "shirt", "en_struck": "tunic", "en_struck_b": "tunic", "en_revived_c": "shirt"}

# MOOD-11: hair in clumps, coifs, hoods with a shoulder cape, undyed homespun and dirt in the skin. Laid over the recipe when it is forged and
# baked (hair_forms.dressed). Good, even wool is for the watch and the well-fed; everybody else wears the sheep's own colour.
_POOR = {"coarse": 1.0, "grime": 0.9}
_ASHEN = {"mottle": {"colours": ["#4C5648", "#717667", "#3E4442"], "amount": 0.6, "scale": 6},      # the struck: grey with a breath of green
          "sores": {"count": 34, "radius": [9, 24], "core": "#4A0C10", "rim": "#4A4846"}}      # open and bloody, the skin round them dead grey: only blood keeps its colour
_HANG = {"hang": True, "skirt_cols": 28, "skirt_rings": 4, "skirt_folds": 7, "skirt_flare_m": 0.05}


def _hair(**k: object) -> dict:
    return {"type": "hair", "key": "hair", **k}


_SHIRT = {"type": "collar", "key": "shirt", "size": "m"}
_WIDE = {"cuff_len_m": 0.155, "cuff_back_m": 0.035, "cuff_roll_m": -0.014}      # a tight dark undersleeve down to the wrist, seen below the wide one
_SLEEVES = {"type": "oversleeve", "key": "sleeve", "above_m": 0.13, "cols": 8}


# LOOK-4 (no cloth colour within 0.05, linear, of the skin colour: the bake would paint it as skin): gowns to the ankle and long cloaks. The hose under a pale gown takes the gown's colour, so a knee that touches the cloth in a long stride does not show.
_GOWN = {"skirt_folds": 8, "skirt_fold_m": 0.022, "skirt_flare_m": 0.085, "skirt_ragged_m": 0.035, "skirt_base_m": 0.066, "skirt_top_m": 0.032}   # stride_*: gown_moves.py; each person's own, searched over 16 clips for the least leg and gown showing through (VIS-35, P3-71)


def _cloak(**k: object) -> dict:
    return {"type": "cloak", "key": "cape", "centre_deg": 90, "span_deg": 176, "cols": 8, "rows": 4, "clear_m": 0.022, "off_top": 0.004, "off_hem": 0.16, "rx": 0.94, "ry": 1.12,
            "top_drop": 0.05, "rag": 0.05, "tilt": 0.05, "sway": 0.03, "swing": 0.8, **k}


def _face(target: int) -> dict:
    """Head and hands keep the triangles of the approved body (its target `target`); trunk and legs pay for new clothes. Their pieces take the empty head lane too."""
    return {"tri_budget": 3950, "head_target_triangles": target, "wide_lane": True}


DRESS = {
    "en_villager": {**_face(1920), "head": {"type": "hair"}, "drop": ["collar"], "texture": _POOR, "tunic": {**_HANG, **_WIDE, "hem_z": 0.55, "seat_in": False, "stride_pull": 1.938, "stride_width_m": 0.13, "stride_heel_m": 0.517, "stride_cap": 0.85, "stride_front": 1.443, "stride_start_m": 0.062, "stride_shin_front": 0.0, "thigh_in": 0.033},
                    "colours": {"tunic": "#4E4536", "sleeve": "#4A4133", "hood": "#3A3228", "hose": "#2E2A24", "cuff": "#1D1A17", "cape": "#2F2A24"},
                    "add": [_hair(cheek=True, side_m=-0.075, back_m=-0.115, wave_m=0.006, locks=[[-62, 0.03, 0.10, 0.007]]),
                            {"type": "caped_hood", "key": "hood", "down": True, "roll": False}, {"type": "neck_folds", "key": "hood"}, _SLEEVES, _cloak(hem_z=0.30, off_top=0.015)]},
    "en_villager_b": {**_face(1792), "head": {"type": "hair", "beard": True}, "texture": _POOR, "tunic": {**_HANG, **_WIDE, **_GOWN, "hem_z": 0.13,
                                "stride_pull": 2.938, "stride_width_m": 0.171, "stride_heel_m": 0.235, "stride_cap": 0.881, "stride_front": 0.957, "stride_start_m": 0.031, "stride_shin_front": 0.592},
                      "colours": {"tunic": "#57503F", "sleeve": "#544C3C", "hose": "#4C4537", "hood": "#40352A", "apron": "#33261B", "cuff": "#1E1B18", "hair": "#6E6A62"},
                      "add": [{"type": "caped_hood", "key": "hood"}, {"type": "beard", "key": "hair", "len_m": 0.045, "volume_m": 0.012, "clumps": 10, "ragged": True}, _SLEEVES]},
    "en_villager_c": {**_face(2150), "lined": ["hair"], "drop": ["collar"], "texture": _POOR, "tunic": {**_HANG, **_WIDE, **_GOWN, "hem_z": 0.10, "skirt_top_m": 0.018, "belt_tight_m": 0.012,
                                "stride_pull": 3.747, "stride_width_m": 0.185, "stride_heel_m": 0.218, "stride_cap": 0.906, "stride_front": 0.515, "stride_start_m": 0.035, "stride_shin_front": 0.737},
                      "colours": {"tunic": "#676660", "sleeve": "#666560", "hose": "#6A6965", "wrap": "#6A6965", "cape": "#37312A", "hair": "#7C7870", "cuff": "#1C1A18", "felt": "#5A544A", "hood": "#383229"},
                      "add": [_hair(cheek=True, bald_m=0.070, side_m=-0.115, back_m=-0.15, temple_m=0.0, fringe_m=0.085, volume_m=0.010, wave_m=0.010, rag_m=0.036, clumps=8, rows=3),
                              {"type": "felt_hat", "key": "felt", "brow_m": 0.054, "cols": 12}, {"type": "caped_hood", "key": "hood", "down": True, "roll": False, "fall_m": 0.15}, {"type": "neck_folds", "key": "hood", "cols": 12},
                              {"type": "beard", "key": "hair", "len_m": 0.06, "volume_m": 0.015, "clumps": 8, "over": True, "ragged": True}, _SLEEVES, _cloak(hem_z=0.22, cols=10, clear_m=0.028)]},
    "en_villager_f": {**_face(1680), "head": {"type": "hair"}, "texture": _POOR, "tunic": {**_HANG, **_WIDE, **_GOWN, "hem_z": 0.07,
                                "stride_pull": 1.52, "stride_width_m": 0.153, "stride_heel_m": 0.202, "stride_cap": 0.901, "stride_front": 1.467, "stride_start_m": 0.022, "stride_shin_front": 0.11, "thigh_in": 0.22},
                      "colours": {"tunic": "#4A4034", "sleeve": "#463C31", "wimple": "#857C69", "cuff": "#6A6250"},
                      "lined": ["wimple"], "add": [{"type": "caped_hood", "key": "wimple", "loose_m": 0.014, "peak_m": 0.008, "fall_m": 0.12, "brow_m": 0.050, "throat": True}, _SLEEVES]},
    "en_villager_f_b": {**_face(1944), "head": {"type": "hair"}, "drop": ["collar"], "texture": _POOR, "tunic": {**_HANG, **_WIDE, **_GOWN, "hem_z": 0.08,
                                "stride_pull": 1.724, "stride_width_m": 0.153, "stride_heel_m": 0.195, "stride_cap": 0.925, "stride_front": 1.436, "stride_start_m": 0.035, "stride_shin_front": 0.11, "thigh_in": 0.22},
                        "colours": {"tunic": "#666560", "sleeve": "#5F5F5B", "hose": "#6A6965", "wrap": "#6A6965", "coif": "#968E7C", "shirt": "#6A6250", "cuff": "#1E1B18"},
                        "add": [{"type": "coif", "key": "coif"}, {**_SHIRT, "lining": True}, _SLEEVES]},
    "en_watchman": {"tri_budget": 3950, "lined": ["hood"], "head": {"type": "hair"}, "texture": {"coarse": 0.3, "grime": 0.5},
                    "add": [{"type": "caped_hood", "key": "hood", "peak_m": 0.020, "fall_m": 0.15}]},
    "en_brigand": {"texture": _POOR, "head": {"type": "hair"}, "colours": {"sleeve": "#4F4A3E", "tunic": "#40382C"},
                   "add": [_hair(cheek=True, bald_m=0.070, side_m=-0.075, back_m=-0.13, temple_m=0.0, volume_m=0.006, clumps=10, rows=4)]},
    "en_brigand_b": {**_face(1234), "texture": _POOR, "colours": {"sleeve": "#5A4636"},
                     "add": [_hair(bald_m=0.075, side_m=-0.065, back_m=-0.12, temple_m=0.0, volume_m=0.004, clumps=10, rows=4),
                             {"type": "neck_folds", "key": "shirt", "volume_m": 0.72, "sag_m": 0.032}, {"type": "beard", "key": "hair", "len_m": 0.085, "fork_m": 0.035, "over": True, "over_m": 0.018}]},
    "en_brigand_c": {"texture": _POOR},
    "en_elite_brigand": {"texture": {"coarse": 0.6, "grime": 0.7},
                         # VIS-23: no red cloth. An ash-pale cloak over dark clothes tells the leader from his men; `colours` stay as they are in the model
                         "paint": {"cloth_sat": 0.0, "repaint": {"cloak": "#888888", "sleeve": "#787878", "hoodc": "#232323"},
                                   "cloak_soil": {"key": "cloak", "hem_z": 0.60, "hem_up_m": 0.34, "shoulder_z": 1.40, "top_z": 1.530, "inside": 0.30,
                                                  "stains": [[0.10, 1.13, 0.095, 0.56], [-0.14, 1.02, 0.080, 0.52], [-0.06, 1.27, 0.060, 0.46], [0.19, 0.95, 0.065, 0.52]]}}},
    # VIS-23: his hips show through the loincloth; there they have the colour of cloth, so that no cloth looks dyed red
    "en_demon": {"paint": {"under_loin": {"colour": "#121212", "from_z": 0.98, "belt_z": 1.275}}},      # heights on his own body, 1.3 times a man
    "en_cross_bearer": {"texture": _POOR, "add": [_hair(bald_m=0.045, side_m=-0.085, back_m=-0.10, volume_m=0.005, clumps=10, rows=4)]},
    "en_penitent": {"texture": _POOR, "head": {"type": "hair"}, "add": [_hair(side_m=-0.10, back_m=-0.10, volume_m=0.006, clumps=8, rows=4),
                                              {"type": "beard", "key": "hair", "len_m": 0.13, "volume_m": 0.010, "clumps": 5}]},
    "en_thrall": {"lined": ["hair"], "texture": {**_POOR, "speck": 6},
                  # the nightshirt follows the thighs and, at the back, the shins: his legs came through it at a natural stride
                  "tunic": {"skirt_cols": 28, "skirt_rings": 4, "stride_pull": 2.4, "stride_width_m": 0.09, "stride_heel_m": 0.18},
                  "add": [_hair(bald_m=0.055, side_m=-0.13, back_m=-0.125, temple_m=0.010, volume_m=0.007, rag_m=0.040, tuck=1.0, nape_m=0.026, clumps=9, rows=4)]},
    "en_revived": {"texture": {"coarse": 0.8}, "add": [_hair(side_m=-0.11, back_m=-0.10, volume_m=0.007, rag_m=0.035, clumps=9, rows=4)]},
    "en_elite_revived": {"texture": {"coarse": 0.6}, "colours": {"hose": "#1E1B22"}, "add": [_hair(bald_m=0.040, side_m=-0.14, back_m=-0.12, volume_m=0.007, rag_m=0.035, clumps=9, rows=4)]},
    "en_revived_c": {"lined": ["hair"], "texture": {"coarse": 0.8}, "add": [_hair(cheek=True, bald_m=0.092, side_m=-0.12, back_m=-0.15, temple_m=-0.004, fringe_m=0.030, volume_m=0.009, rag_m=0.040, tuck=1.0, nape_m=0.026, clumps=9, rows=4)]},
    "en_struck": {"skin": "#5C6255", "lined": ["hair"], "paint": _ASHEN, "texture": {"coarse": 0.8},
                  "add": [_hair(cover=True, bald_m=0.030, side_m=-0.045, back_m=-0.115, volume_m=0.009, rag_m=0.028, clumps=9, rows=4)]},
    "en_struck_b": {"skin": "#64685A", "paint": _ASHEN, "texture": {"coarse": 0.8}},
    "en_struck_c": {"skin": "#5C6156", "lined": ["linen"], "paint": _ASHEN, "drop": ["headwrap"],
                    "add": [{"type": "headwrap", "key": "linen", "u": [0.3, 0.5, 0.7, 0.88], "cap": True}]},
    "en_elite_struck": {"skin": "#5E6456", "paint": _ASHEN, "texture": {"coarse": 0.8}},
}

"""P3-O: the texture set of the leather work gloves, bracer and wrap-strip of the first-person hands: albedo, normal, roughness, occlusion, 1024 px.

Called by forge_fp_hands.py. Like fp_hands_paint.py the mesh is rasterised into its UV layout and every texel knows its 3D position, normal and its tag
(hand and cuff, bracer, wrap), so that seams and stitches meet no UV seam. Dark brown to black cowhide worn grey-tan at the knuckles, fingertips and palm
pads; welted side seams along every finger with light thread; sewn ribs on the back of the hand; a reinforcement patch on the palm; creased finger joints;
a stitched cuff; a laced bracer with a buckle; a twisted cord wrap. Deterministic: fixed seeds, numpy only. Not run by itself."""
from __future__ import annotations

from pathlib import Path

import numpy as np

import fp_hands_paint as base
from fp_hands_paint import SIZE, FINGERS, _seg_dist, _smooth, dilate, fbm, vnoise

LEATHER = np.array([0.215, 0.140, 0.090])        # sRGB: dark brown, nearly black in a shadow
LEATHER_WORN = np.array([0.370, 0.275, 0.190])   # grey-tan where the hand wears it through
LEATHER_PALM = np.array([0.235, 0.160, 0.105])
BRACER_COL = np.array([0.170, 0.120, 0.090])
THREAD = np.array([0.520, 0.455, 0.350])
CORD = np.array([0.290, 0.250, 0.195])
IRON = np.array([0.300, 0.290, 0.280])
GRIME = np.array([0.075, 0.058, 0.045])


def rasterise(arr: dict, size: int) -> dict[str, np.ndarray]:
    """base.rasterise plus the bracer and wrap tags."""
    out = base.rasterise(arr, size)
    for key in ("bracer", "wrap"):
        a2 = dict(arr)
        a2["nails"] = arr[key]
        out[key] = base.rasterise(a2, size)["nail"]
    return out


def paint_glove(arr: dict, lh: dict, hs: float, out_dir: Path, info: dict) -> dict:
    ras = rasterise(arr, SIZE)
    valid = ras["valid"]
    idx = np.nonzero(valid.ravel())[0]
    P = ras["pos"].reshape(-1, 3)[idx]
    N = ras["nor"].reshape(-1, 3)[idx]
    tag_b = ras["bracer"].ravel()[idx] > 0.5
    tag_w = ras["wrap"].ravel()[idx] > 0.5
    hand = ~(tag_b | tag_w)
    wl = np.array([lh["hand_l"].x, lh["hand_l"].y, lh["hand_l"].z])
    e = np.array([lh["lowerarm_l"].x, lh["lowerarm_l"].y, lh["lowerarm_l"].z])
    axis = wl - e
    axis /= np.linalg.norm(axis)
    rel = P - wl
    d = rel @ axis                                    # metres along the forearm from the wrist (negative: towards the elbow)
    seed = 7077

    def joint(name: str) -> np.ndarray:
        v = lh[name]
        return wl + hs * (np.array([v.x, v.y, v.z]) - wl)

    back = np.clip(N[:, 2] * 1.4 + 0.05, -1.0, 1.0)
    dorsal = _smooth(-0.15, 0.35, back)
    palmar = 1.0 - dorsal
    n_low = fbm(P, 24.0, seed, 3)
    n_mid = fbm(P, 90.0, seed + 5, 3)
    grain = vnoise(P, 480.0, seed + 9)
    fine = vnoise(P, 1500.0, seed + 11)
    crack = np.abs(vnoise(P, 160.0, seed + 13) - 0.5) * 2.0
    crack2 = np.abs(vnoise(P + 2.3, 230.0, seed + 15) - 0.5) * 2.0
    cracks = np.clip(1.0 - np.minimum(crack, crack2) * 11.0, 0.0, 1.0)          # a net of fine cracks in dry leather

    # ---------------- fingers: distance to the bone segments, joint creases, side seams
    chains = {f: [joint(f"{f}_0{k}_l") for k in (1, 2, 3)] + [joint(f"{f}_04_leaf_l")] for f in FINGERS}
    chains["thumb"] = [joint(f"thumb_0{k}_l") for k in (1, 2, 3)] + [joint("thumb_04_leaf_l")]
    crease = np.zeros(len(P))
    tip_w = np.zeros(len(P))
    pad_w = np.zeros(len(P))
    on_any_finger = np.zeros(len(P), bool)
    stitch = np.zeros(len(P))
    seam_groove = np.zeros(len(P))
    knuckle_w = np.zeros(len(P))
    for fname, pts in chains.items():
        a = pts[3] - pts[0]
        ln = np.linalg.norm(a)
        au = a / ln
        along = (P - pts[0]) @ au
        perp = np.linalg.norm(P - pts[0] - np.outer(along, au), axis=1)
        on = (perp < 0.019) & (along > -0.004) & (along < ln + 0.006)
        on_any_finger |= on
        for ji, jp in enumerate(pts[:3]):
            jd = (P - jp) @ au
            env = np.exp(-(jd / 0.0058) ** 2) * on
            lines = np.zeros(len(P))
            for oi, off in enumerate((-0.0020, 0.0022)):
                wob = (vnoise(P, 240.0, seed + 70 + oi + 7 * ji) - 0.5) * 0.0018
                lines = np.maximum(lines, np.exp(-((jd - off + wob) / 0.0013) ** 2) * (0.6 + 0.4 * vnoise(P, 130.0, seed + 90 + oi)))
            crease += env * lines * (0.7 if ji == 0 else 1.0)
        tip_w = np.maximum(tip_w, _smooth(ln * 0.70, ln * 1.0, along) * on)
        pad_w = np.maximum(pad_w, np.exp(-((along - 0.45 * ln) / 0.016) ** 2) * on * palmar)
        # the side seam runs where the normal is sideways: |N.z| small, and sewn with dashes along the finger
        side = np.exp(-((N[:, 2]) / 0.16) ** 2) * on * _smooth(0.0, 0.01, along) * (1.0 - _smooth(ln * 0.9, ln * 1.02, along))
        dash = (np.sin(along * 2 * np.pi / 0.0036) > -0.1).astype(float)
        seam_groove = np.maximum(seam_groove, side)
        stitch = np.maximum(stitch, np.exp(-((N[:, 2] - 0.20) / 0.05) ** 2) * on * dash * (along > 0.003) * (along < ln * 0.9))
        stitch = np.maximum(stitch, np.exp(-((N[:, 2] + 0.20) / 0.05) ** 2) * on * dash * (along > 0.003) * (along < ln * 0.9))
        knuckle_w = np.maximum(knuckle_w, np.exp(-(np.linalg.norm(P - pts[0], axis=1) / 0.012) ** 2))
    crease = np.clip(crease, 0.0, 1.0)
    thumb_pts = chains["thumb"]

    # ---------------- the back of the hand: sewn ribs from the knuckles to the wrist, a welted edge at the wrist
    ribs = np.zeros(len(P))
    rib_stitch = np.zeros(len(P))
    mcp = [joint(f"{f}_01_l") for f in FINGERS]
    for i in range(3):
        a = (mcp[i] + mcp[i + 1]) * 0.5 + np.array([0.0, 0.0, 0.0])
        b = wl + np.array([0.012, 0.0, 0.0]) * 0.0 + (a - wl) * 0.18
        dd, tt = _seg_dist(P, a, b)
        ribs = np.maximum(ribs, np.exp(-(dd / 0.0016) ** 2) * dorsal * (tt < 0.98))
        for sgn in (-1.0, 1.0):
            line = np.exp(-((dd - sgn * 0.0035) / 0.0007) ** 2) * dorsal
            dash = (np.sin(tt * np.linalg.norm(a - b) * 2 * np.pi / 0.0034) > -0.15).astype(float)
            rib_stitch = np.maximum(rib_stitch, line * dash * (tt < 0.98))
    # the wrist welt and the stitched hem of the cuff
    welt = np.exp(-((d - (-0.014)) / 0.0022) ** 2) * hand
    welt_stitch = np.exp(-((d - (-0.0075)) / 0.0007) ** 2) * hand * (np.sin(np.arctan2(rel[:, 2], rel[:, 1]) * 32.0) > -0.1)
    hem = np.exp(-((d - (-0.060)) / 0.0035) ** 2) * hand
    hem_stitch = np.exp(-((d - (-0.052)) / 0.0007) ** 2) * hand * (np.sin(np.arctan2(rel[:, 2], rel[:, 1]) * 40.0) > -0.1)
    cuff_zone = hand * _smooth(-0.012, -0.03, d)
    # the palm patch: a reinforcement of thicker leather round the heel of the thumb and the palm
    centre = (mcp[0] + mcp[3]) * 0.5 + (wl - (mcp[0] + mcp[3]) * 0.5) * 0.30
    patch_d = np.linalg.norm((P - centre) * np.array([1.0, 0.8, 1.0]), axis=1)
    patch = _smooth(0.034, 0.030, patch_d) * palmar * hand * (1.0 - on_any_finger)
    patch_edge = np.exp(-((patch_d - 0.0315) / 0.0016) ** 2) * palmar * hand * (1.0 - on_any_finger)
    patch_stitch = np.exp(-((patch_d - 0.0285) / 0.0007) ** 2) * palmar * hand * (np.sin(np.arctan2(P[:, 1] - centre[1], P[:, 0] - centre[0]) * 36.0) > -0.1) * (1.0 - on_any_finger)

    # ---------------- bracer and wrap
    t_of = (P - e) @ axis
    b0, b1 = info["bracer_t"]
    rows = np.array(info["bracer_rows"])
    cy = np.interp(t_of, rows[:, 0], rows[:, 1])
    cz = np.interp(t_of, rows[:, 0], rows[:, 2])
    ang = np.arctan2(P[:, 2] - cz, P[:, 1] - cy)
    bz = (t_of - b0) / max(b1 - b0, 1e-6)              # 0..1 across the band
    edge_d = np.minimum(t_of - b0, b1 - t_of)
    b_stitch = np.exp(-((edge_d - 0.0042) / 0.0006) ** 2) * (np.sin(ang * 90.0) > -0.1) * tag_b
    b_edge = np.exp(-((edge_d - 0.0012) / 0.0012) ** 2) * tag_b
    lace_c = np.abs(ang - 1.57)
    eyelets = np.exp(-((lace_c - 0.20) / 0.035) ** 2) * (np.abs(((t_of - b0) / 0.0085) % 1.0 - 0.5) < 0.18) * tag_b * (edge_d > 0.004)
    lace = np.zeros(len(P))
    for sgn in (-1.0, 1.0):
        lace = np.maximum(lace, np.exp(-((np.abs((ang - 1.57) * 0.045 - sgn * (t_of - (b0 + b1) * 0.5) * 0.9 + 0.0)) / 0.0026) ** 2) * (lace_c < 0.22) * tag_b)
    buckle = np.exp(-(((ang - 0.55) / 0.15) ** 8)) * np.exp(-(((bz - 0.5) / 0.42) ** 8)) * tag_b
    buckle_hole = np.exp(-((ang - 0.55) / 0.045) ** 2) * np.exp(-(((bz - 0.5) / 0.20) ** 2)) * tag_b
    wr_twist = 0.5 + 0.5 * np.sin(t_of * 1500.0 + ang * 9.0 + n_mid * 4.0)

    # ================== colour ==================
    col = np.tile(LEATHER, (len(P), 1))
    col = col * (1.0 + ((n_low - 0.5) * 0.35 + (n_mid - 0.5) * 0.18)[:, None])
    col = col * (1.0 + ((grain - 0.5) * 0.12 + (fine - 0.5) * 0.06)[:, None])
    palm_col = LEATHER_PALM
    col = col * (1 - (palmar * hand)[:, None] * 0.6) + (palmar * hand)[:, None] * 0.6 * palm_col * (1.0 + (n_low - 0.5)[:, None] * 0.35)
    col = col * (1 - patch[:, None] * 0.35) + patch[:, None] * 0.35 * np.array([0.165, 0.115, 0.082])
    # wear: the knuckles, fingertips, finger pads and the thumb are worn to a grey-tan, in blotches
    worn_n = _smooth(0.42, 0.78, fbm(P + 4.0, 38.0, seed + 21, 3))
    wear = np.clip(knuckle_w * dorsal * 0.8 + tip_w * 0.85 + pad_w * 0.7 + worn_n * 0.28 * (1.0 + 0.8 * dorsal), 0.0, 1.0) * hand
    wear *= 0.55 + 0.45 * _smooth(0.3, 0.7, fbm(P + 8.0, 70.0, seed + 23, 3))
    col = col * (1 - wear[:, None] * 0.62) + wear[:, None] * 0.62 * LEATHER_WORN
    col = col * (1 - (cracks * hand)[:, None] * 0.18) + (cracks * hand)[:, None] * 0.18 * (LEATHER_WORN * 0.55)
    # grime: dark in the creases, at the seams, along the cuff, and a soot smudge on the back
    grime = np.clip(_smooth(0.45, 0.82, fbm(P + 5.0, 50.0, seed + 31, 4)) * 0.45 + crease * 0.55 + seam_groove * 0.30 + cuff_zone * 0.2, 0.0, 1.0)
    col = col * (1 - grime[:, None] * 0.45) + grime[:, None] * 0.45 * GRIME
    # seams and stitches
    groove = np.clip(seam_groove * 0.8 + ribs * 0.5 + welt * 0.8 + hem * 0.8 + patch_edge * 0.8, 0.0, 1.0)
    col = col * (1 - groove[:, None] * 0.35) + groove[:, None] * 0.35 * GRIME * 1.3
    thread = np.clip(stitch + rib_stitch + welt_stitch + hem_stitch + patch_stitch, 0.0, 1.0)
    thread_col = THREAD * (0.7 + 0.3 * grain[:, None]) * (1.0 - 0.35 * grime[:, None])
    col = col * (1 - thread[:, None] * 0.85) + thread[:, None] * 0.85 * thread_col
    # the turned-over edge of the cuff is lighter and worn
    cuff_edge = np.clip(hem * 0.6, 0.0, 1.0)
    col = col * (1 - cuff_edge[:, None] * 0.4) + cuff_edge[:, None] * 0.4 * LEATHER_WORN
    # ---- bracer
    bcol = np.tile(BRACER_COL, (len(P), 1)) * (1.0 + ((n_low - 0.5) * 0.4 + (n_mid - 0.5) * 0.2 + (grain - 0.5) * 0.12)[:, None])
    bwear = np.clip(b_edge * 0.8 + _smooth(0.5, 0.8, fbm(P + 2.0, 50.0, seed + 41, 3)) * 0.4, 0.0, 1.0)
    bcol = bcol * (1 - bwear[:, None] * 0.5) + bwear[:, None] * 0.5 * LEATHER_WORN
    bcol = bcol * (1 - (b_stitch)[:, None] * 0.85) + b_stitch[:, None] * 0.85 * THREAD
    bcol = bcol * (1 - lace[:, None] * 0.9) + lace[:, None] * 0.9 * THREAD * 0.9
    bcol = bcol * (1 - eyelets[:, None] * 0.9) + eyelets[:, None] * 0.9 * np.array([0.05, 0.04, 0.03])
    bcol = bcol * (1 - buckle[:, None] * 0.95) + buckle[:, None] * 0.95 * IRON * (0.8 + 0.4 * grain[:, None])
    bcol = bcol * (1 - buckle_hole[:, None] * 0.85) + buckle_hole[:, None] * 0.85 * np.array([0.04, 0.035, 0.03])
    ccol = np.tile(CORD, (len(P), 1)) * (0.62 + 0.55 * wr_twist[:, None]) * (1.0 + (n_low - 0.5)[:, None] * 0.3)
    col = np.where(tag_b[:, None], bcol, col)
    col = np.where(tag_w[:, None], ccol, col)
    col = np.clip(col, 0.015, 0.9)

    # ================== height / roughness / occlusion ==================
    h = (grain - 0.5) * 0.03 + (fine - 0.5) * 0.02 + (n_mid - 0.5) * 0.006
    h -= crease * 0.5 + cracks * hand * 0.03
    h -= groove * 0.5
    h += thread * 0.22
    h += (ribs + welt * 1.0 + hem * 0.7 + patch_edge * 0.5) * 0.18
    h += buckle * 0.35 - buckle_hole * 0.5 - lace * 0.15 + eyelets * 0.25
    h += tag_w * (wr_twist - 0.5) * 0.45
    h -= wear * 0.08
    rough = 0.72 + (n_mid - 0.5) * 0.20 + grime * 0.12 - np.clip(palmar * hand * 0.22, 0.0, 0.3) + wear * 0.12 + cracks * 0.08
    rough = np.where(tag_b, 0.60 + (n_mid - 0.5) * 0.2 - b_edge * 0.1, rough)
    rough = np.where(buckle > 0.5, 0.40, rough)
    rough = np.where(tag_w, 0.9, rough)
    rough = np.clip(rough, 0.25, 1.0)
    ao = np.clip(1.0 - crease * 0.5 - groove * 0.35 - grime * 0.12 - seam_groove * 0.2, 0.4, 1.0)

    def to_img(v: np.ndarray, ch: int) -> np.ndarray:
        img = np.zeros((SIZE * SIZE, ch))
        img[idx] = v.reshape(len(idx), ch)
        return img.reshape(SIZE, SIZE, ch)

    alb_img = dilate(to_img(col, 3), valid)
    h_img = dilate(to_img(h, 1)[..., 0], valid)
    for _ in range(1):
        h_img = (h_img + np.roll(h_img, 1, 0) + np.roll(h_img, -1, 0) + np.roll(h_img, 1, 1) + np.roll(h_img, -1, 1)) / 5.0
    gy, gx = np.gradient(h_img)
    strength = 7.0
    nx, ny = -gx * strength, -gy * strength
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nrm_img = np.stack([nx / ln, ny / ln, nz / ln], axis=2) * 0.5 + 0.5
    rough_img = dilate(to_img(rough, 1)[..., 0], valid)
    ao_img = dilate(to_img(ao, 1)[..., 0], valid)
    out_dir.mkdir(parents=True, exist_ok=True)
    files = {
        "fp_skin_albedo.png": base._rgb8(alb_img),
        "fp_skin_normal.png": base._rgb8(nrm_img),
        "fp_skin_roughness.png": base._rgb8(np.stack([rough_img] * 3, axis=2)),
        "fp_skin_ao.png": base._rgb8(np.stack([ao_img] * 3, axis=2)),
    }
    for name, img in files.items():
        base._write_png(out_dir / name, img)
    return {"files": sorted(files), "size": SIZE, "uv_coverage": round(float(valid.mean()), 3)}

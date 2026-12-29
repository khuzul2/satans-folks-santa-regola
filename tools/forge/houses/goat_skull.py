"""A goat's skull without its lower jaw, horns on: shaped as a distance field, drawn as triangles in three levels of detail. Its own axes: u to the right,
v up from the muzzle to the crown, n out of the face; its middle lies between the eyes. Metres of a big old billy."""
import numpy as np
from skimage import measure

from layout import AGE_PLAIN
from mesh import fbm, noise

SCALE = 1.35
STEP = 0.0034
SHARE = (0.14, 0.042, 0.012)                # of the field's triangles, per level of detail
HORN = np.array([(0.021, 0.060, 0.010), (0.029, 0.105, 0.006), (0.047, 0.158, -0.006), (0.078, 0.205, -0.026), (0.118, 0.236, -0.048), (0.157, 0.246, -0.062)])


def ball(p, at, r):
    q = (p - np.array(at)) / np.array(r)
    k = np.linalg.norm(q, axis=-1)
    return (k - 1) * np.min(r)


def rod(p, a, b, ra, rb, flat=1.0):
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    t = np.clip(((p - a) @ d) / (d @ d), 0, 1)
    q = p - a - t[..., None] * d
    q = q * np.array([flat, 1, 1])
    return np.linalg.norm(q, axis=-1) - (ra + (rb - ra) * t)


def join(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def cut(a, b, k):
    return -join(-a, b, k)


def horn_line(t):
    """The middle of the right horn, t from 0 at its root to 1."""
    s = np.linspace(0, 1, len(HORN))
    fine = np.linspace(0, 1, 80)
    line = np.stack([np.interp(fine, s, HORN[:, i]) for i in range(3)], 1)
    k = np.ones(15) / 15
    line = np.stack([np.convolve(np.pad(line[:, i], 7, mode="reflect", reflect_type="odd"), k, "valid") for i in range(3)], 1)
    return np.stack([np.interp(t, fine, line[:, i]) for i in range(3)], -1)


def field(p):
    """Distance to the bone, and to the horns apart from it."""
    q = p.copy()
    q[..., 0] = np.abs(q[..., 0])                                                # both sides alike; what makes it one goat comes from the noise
    d = ball(q, (0, 0.036, -0.010), (0.043, 0.050, 0.047))                        # the braincase
    d = join(d, ball(q, (0, 0.040, 0.018), (0.041, 0.034, 0.024)), 0.020)         # the brow between the horns
    d = join(d, rod(q, (0, 0.022, 0.014), (0, -0.128, 0.001), 0.037, 0.0175, 1.12), 0.018)      # the long face
    d = join(d, rod(q, (0, 0.010, 0.034), (0, -0.112, 0.0135), 0.013, 0.007), 0.012)            # the ridge of the nose
    d = join(d, rod(q, (0.013, -0.108, 0.000), (0.0085, -0.166, 0.002), 0.0075, 0.0045), 0.008)   # the two prongs of the muzzle
    d = join(d, rod(q, (0.019, -0.036, -0.022), (0.016, -0.108, -0.016), 0.0125, 0.009), 0.012)   # the upper jaw
    ring = q - np.array([0.043, 0.002, 0.013])
    axis = np.array([0.90, 0.02, 0.436])
    axis = axis / np.linalg.norm(axis)
    along = ring @ axis
    flat = np.linalg.norm(ring - along[..., None] * axis, axis=-1)
    d = join(d, np.hypot(flat - 0.0215, along) - 0.0052, 0.007)                    # the rim of the eye
    d = join(d, rod(q, (0.050, -0.012, 0.000), (0.041, 0.028, -0.030), 0.0055, 0.006), 0.006)     # the cheekbone's arch
    d = join(d, rod(q, (0.021, 0.050, 0.008), (0.026, 0.078, 0.008), 0.021, 0.0195), 0.010)       # the cores of the horns
    d = cut(d, ball(q, (0.055, 0.001, 0.0185), (0.0205, 0.0205, 0.030)), 0.004)    # the eye's hollow
    d = cut(d, ball(q, (0.029, 0.003, 0.007), (0.018, 0.016, 0.016)), 0.004)
    d = cut(d, ball(q, (0, -0.134, 0.020), (0.0098, 0.034, 0.020)), 0.004)         # the nose
    d = cut(d, ball(q, (0.0185, -0.090, 0.0225), (0.0035, 0.030, 0.012)), 0.005)   # slits beside its bones
    d = cut(d, ball(q, (0.036, -0.036, 0.010), (0.010, 0.017, 0.012)), 0.012)      # the dent before the eye
    d = cut(d, ball(q, (0.043, 0.030, 0.004), (0.010, 0.018, 0.013)), 0.008)       # the temple
    v = q[..., 1]
    teeth = np.maximum(np.abs(q[..., 0] - 0.0195) - 0.0062, np.maximum(-0.041 - q[..., 2], np.maximum(v + 0.034, -0.098 - v)))
    teeth = np.maximum(teeth, 0.0011 + 0.0016 * -np.abs(np.cos(np.pi * (v + 0.034) / 0.0107)) * 1.6 + np.maximum(teeth, -0.004) * 0)
    d = join(d, np.where(q[..., 2] < -0.018, teeth, 0.02), 0.002)
    t = np.linspace(0, 1, 60)
    line = horn_line(t)
    best = np.full(q.shape[:-1], 1.0)
    for i in range(59):
        a, b = line[i], line[i + 1]
        e = b - a
        s = np.clip(((q - a) @ e) / (e @ e), 0, 1)
        at = (i + s) / 59
        w = q - a - s[..., None] * e
        rings = 0.0011 * np.sin(at * 2 * np.pi * 15) * np.clip(1.15 - at, 0, 1)
        r = 0.0218 * (1 - at) ** 0.72 + 0.0022 + rings
        best = np.minimum(best, np.linalg.norm(w * np.array([1.0, 1.0, 0.80]), axis=-1) - r)
    return d, best


def sculpt():
    lo, hi = np.array([-0.175, -0.185, -0.085]), np.array([0.175, 0.265, 0.062])
    n = np.ceil((hi - lo) / STEP).astype(int) + 1
    g = np.stack(np.meshgrid(*[lo[i] + STEP * np.arange(n[i]) for i in range(3)], indexing="ij"), -1)
    bone, horn = [], []
    for part in g:
        a, b = field(part)
        bone.append(a)
        horn.append(b)
    bone, horn = np.array(bone), np.array(horn)
    crumbled = 0.0010 * fbm(g[..., 0] * 90 + g[..., 2] * 40, g[..., 1] * 90 - g[..., 2] * 31, 5)      # weathered, and not the same on both sides
    whole = np.minimum(bone + crumbled, horn + 0.5 * crumbled)
    p, tri, _, _ = measure.marching_cubes(whole, 0.0, spacing=(STEP,) * 3)
    return p + lo, tri


def thinned(p, tri, share):
    import bpy
    me = bpy.data.meshes.new("skull")
    me.from_pydata(p.tolist(), [], tri.tolist())
    ob = bpy.data.objects.new("skull", me)
    bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("d", "DECIMATE")
    m.ratio = share
    m.use_collapse_triangulate = True
    done = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    done.calc_loop_triangles()
    out = np.array([v.co[:] for v in done.vertices]), np.array([t.vertices[:] for t in done.loop_triangles])
    bpy.data.objects.remove(ob)
    return out


def look(p):
    """Normals from the field, and how bright each point is: hollows dark, horns dark, joints of the skull drawn as thin lines."""
    e = 0.0016
    total = lambda q: np.minimum(*field(q))
    n = np.stack([total(p + e * np.eye(3)[i]) - total(p - e * np.eye(3)[i]) for i in range(3)], 1)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    open_ = np.ones(len(p))
    for far, w in ((0.006, 0.35), (0.014, 0.35), (0.028, 0.30)):
        open_ -= w * np.clip(1 - total(p + n * far) / far, 0, 1)
    bone, horn = field(p)
    q = np.abs(p[:, 0])
    tone = 1.42 * np.clip(open_, 0.03, 1) ** 1.6
    tone *= 1 + 0.20 * noise(p[:, 0] * 55 + 3, p[:, 1] * 55 + p[:, 2] * 40, 9) + 0.10 * noise(p[:, 0] * 160, p[:, 1] * 160 + p[:, 2] * 90, 10)
    seam = np.minimum(np.abs(p[:, 0] + 0.0012 * np.sin(p[:, 1] * 700)), np.abs(p[:, 1] - 0.022 - 0.0016 * np.sin(q * 900)) + (q > 0.03))
    tone *= np.where(n[:, 2] > 0.3, 1 - 0.45 * np.clip(1 - seam / 0.0016, 0, 1), 1.0)
    tone *= 1 - 0.35 * np.clip((-0.10 - p[:, 1]) / 0.06, 0, 1)
    tone = np.where(horn < bone, 0.40 * (1 + 0.30 * noise(p[:, 0] * 40, p[:, 1] * 130 + p[:, 2] * 60, 11)) * np.clip(open_ + 0.25, 0.3, 1), tone)
    return n, np.clip(tone, 0.03, 1.9)


def add(surface, frame):
    from mesh import Frame
    own = Frame(frame.o, SCALE * frame.m[0], SCALE * frame.m[2], up=SCALE * frame.m[1])
    p, tri = sculpt()
    none = np.zeros((0, 3), int)
    for level, share in enumerate(SHARE):
        q, t = thinned(p, tri, share)
        n, tone = look(q)
        face = np.cross(q[t[:, 1]] - q[t[:, 0]], q[t[:, 2]] - q[t[:, 0]])
        n = np.where((np.linalg.norm(n, axis=1, keepdims=True) > 0.5), n, [0, 0, 1.0])
        del face
        surface.add(own, q, n, tone, (AGE_PLAIN, 0.0), [t if i == level else none for i in range(3)])

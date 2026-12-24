"""The outline of a splayed raw sheep skin (MOOD-8), shared by its model (forge_mood.py) and its painted texture (paint_mood_textures.py).

Half outline from the neck down: (x, z) in shares of half the width and of the height, z up. The texture is a map of one whole skin,
not a tile: `uv` lays it over the outline with a margin, so that the dried edge, the ribs and the folds of the legs fall where they belong."""

HALF = [(0.0, 0.97), (0.16, 0.93), (0.42, 0.90), (0.72, 0.99), (0.95, 1.00), (0.90, 0.90), (0.62, 0.78), (0.49, 0.64), (0.47, 0.50),
        (0.52, 0.36), (0.72, 0.24), (0.98, 0.10), (0.90, 0.02), (0.62, 0.10), (0.34, 0.20), (0.20, 0.12), (0.15, 0.00), (0.0, -0.03)]
FORE_FOOT, HIND_FOOT = 4, 11                 # the points of HALF that are tied to the poles
FEET = [(sx * HALF[i][0], HALF[i][1]) for i in (FORE_FOOT, HIND_FOOT) for sx in (1, -1)]
MARGIN = 0.12


def outline() -> list[tuple[float, float]]:
    return HALF + [(-x, z) for x, z in reversed(HALF[1:-1])]


def uv(x: float, z: float) -> tuple[float, float]:
    return 0.5 + 0.5 * x / (1.0 + MARGIN), (z + MARGIN) / (1.0 + 2.0 * MARGIN)

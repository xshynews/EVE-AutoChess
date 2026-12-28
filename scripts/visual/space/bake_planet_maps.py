"""Offline Serenity material bake. Run with the eve-assets directory as argument.

Requires NumPy, Pillow and opencv-python. All maps store linear shader data.
The game only needs the imported PNGs, never the client cache or this script.
"""

import struct
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image


def read_index(cache):
    prefix = "res:/dx9/model/worldobject/planet/"
    with (cache / "serenity/resfileindex.txt").open(encoding="utf8") as index:
        return {key[len(prefix):-4]: cache / "ResFiles" / path
                for key, path, *_ in (line.split(",") for line in index)
                if key.startswith(prefix) and key.endswith(".dds")}


def dds(name):
    path = sources[name]
    with path.open("rb") as f:
        header = f.read(128)
        h, w = struct.unpack_from("<II", header, 12)
        # Legacy DDS files with a single red mask and no luminance flag.
        if header[88] == 8:
            return np.frombuffer(f.read(h * w), np.uint8).reshape(h, w)
    with Image.open(path) as image:
        return np.asarray(image)


def store(name, data):
    Image.fromarray(np.clip(data, 0, 255).round().astype(np.uint8)).save(out / (name + ".png"))


def sample(data, x, y):
    h, w = data.shape[:2]
    return cv2.remap(data, x * w - .5, y * h - .5, cv2.INTER_LINEAR,
                     borderMode=cv2.BORDER_WRAP).astype(np.float32)


def field(name, channel=0):
    data = dds(name)
    if data.ndim > 2:
        data = data[:, :, channel]
    return cv2.resize(data, (2048, 2048), interpolation=cv2.INTER_AREA)


def globe(plane, cap):
    # The terrain tiles are square. Wrap twice at the equator, then blend
    # to a polar projection so neither pole degenerates into radial streaks.
    poles = sample(cap, .5 + .8 * east, .5 + .8 * north)
    return sample(plane, 2 * u, v) * (1 - blend) + poles * blend


def crust():
    land = globe(field("terrestrial/terrestrial03_h"), field("terrestrial/terrestrial01_h"))
    mountain = sample(field("terrestrial/terrestrial01_h"), u, .5 * v)
    store("continents", land * 1.3 + mountain * .72)
    lights = sample(field("terrestrial/citylight01_g"), 3 * u, v * 1.5)
    store("cities", lights * (1 - blend))
    ice = globe(field("ice/ice02_h"), field("ice/ice01_h"))
    store("ice", ice + .32 * (sample(field("ice/icedetail01_p", 1), 4 * u, 2 * v) - 70))
    moon = globe(field("moon/moon03_h"), field("moon/moon02_h"))
    store("regolith", moon + .42 * (sample(field("moon/moondetail02_p"), 4 * u, v * 2) - 85))
    basalt = globe(field("lava/lava01_h"), field("lava/lava04_h"))
    magma = sample(field("lava/lavamagma01_p", 3), 4 * u, 2 * v)
    store("basalt", basalt * 1.62 + (magma - 11) * .85)


def weather():
    cloud = sample(field("terrestrial/clouddense02_m"), u, v)
    cirrus = sample(field("terrestrial/cloudsparse03_m"), u + .27, v)
    cap = sample(field("terrestrial/clouddensecap02_m"), .5 + .8 * east, .5 + .8 * north)
    store("clouds", (cloud * .87 + cirrus * .48) * (1 - blend) + cap * blend)
    store("lightning", dds("thunderstorm/lightning01_g")[:, :, 0])


def belts():
    # Advect the EVE colour masks through their flow map and curl them
    # around oblate vortices once, leaving zonal drift to the shader.
    flow = dds("gasgiant/gasgiant01_p")
    warp = sample(flow, u * 2, v)[:, :, :2] / 255 - .5
    x, y = u + warp[:, :, 0] * .016, v + warp[:, :, 1] * .038
    eye = np.zeros_like(u)
    for cx, cy, radius, spin in [(.264, .535, .044, 5), (.46, .33, .032, -3),
                                 (.67, .61, .04, 4), (.89, .43, .045, -4)]:
        dx, dy = x - cx, y - cy
        r2 = (dx * dx + dy * dy) / radius**2
        angle = spin * np.exp(-r2)
        eye += 49 * np.exp(-r2 * 7) - 32 * np.exp(-((r2 - .26) * 8)**2)
        x = cx + dx * np.cos(angle) - dy * np.sin(angle)
        y = cy + dy * np.cos(angle) + dx * np.sin(angle)
    eddies = sample(dds("gasgiant/gasgiantdetail02_m")[:, :, 0], x * 5, y * 6) - 67
    bands = sample(dds("gasgiant/gasgiant02_d"), x, y + eddies * .000055)
    grain = sample(dds("gasgiant/gasgiantdetail03_m")[:, :, 0], x * 9, y * 12) - 79
    store("belts", bands[:, :, 0] * .74 + bands[:, :, 1] * .29 - 18
          + eddies * .31 + grain * .23 - eye)
    store("rings", dds("gasgiant/gasgiantring01_d")[:8])


def scattering():
    # Each row of the atlas carries adjacent in-scattering and sunlight LUTs.
    rows = []
    for body in ("terrestrial", "tg_", "lava", "ice", "sandstorm", "plasma", "thunderstorm"):
        pair = [dds("preset/" + body + "scatter" + kind + "01_d")[:, :, :3] for kind in ("hue", "light")]
        rows.append(np.hstack([cv2.resize(a, (128, 128), interpolation=cv2.INTER_AREA) for a in pair]))
    store("scattering", np.vstack(rows))


if __name__ == "__main__":
    sources = read_index(Path(sys.argv[1]))
    out = Path(__file__).resolve().parents[3] / "assets/space/planets"
    out.mkdir(parents=True, exist_ok=True)
    v, u = np.indices((1024, 2048), dtype=np.float32)
    u, v = (u + .5) / 2048, (v + .5) / 1024
    east = np.sin(2 * np.pi * u) * np.sin(np.pi * v)
    north = np.cos(2 * np.pi * u) * np.sin(np.pi * v)
    blend = np.clip((np.abs(v - .5) - .3) * 12, 0, 1)
    blend = blend * blend * (3 - 2 * blend)
    scattering()
    crust()
    weather()
    belts()

"""Generate every app icon from the Medic Billing logo.

Source artwork: assets/icon/app_icon_source.png (white/blue horse + medical
cross logo on a black background).

Outputs
-------
assets/images/app_icon.png                 in-app brand logo (rounded tile)
android/app/src/main/res/mipmap-*/         legacy launcher icons (rounded tile)
android/app/src/main/res/mipmap-*/         adaptive-icon foregrounds (transparent art)
windows/runner/resources/app_icon.ico      Windows multi-size icon (16..256 px)
public/favicon.ico, public/favicon.png     web favicon + apple-touch-icon

Usage (needs Pillow and numpy):
    python scripts/generate_app_icons.py [--source path\\to\\logo.png]
"""

from __future__ import annotations

import argparse
import io
import random
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_SOURCE = ROOT / "assets" / "icon" / "app_icon_source.png"

# --- Tile framing (in source-image pixels) ---------------------------------
# The artwork's bounding box is centred and scaled so it fills ~82% of the
# tile width, leaving an even black margin on every side.
FRAME_SIDE = 1205.0
CORNER_RATIO = 0.22  # rounded-square corner radius as a fraction of the size
BG_THRESHOLD = 6  # channel values <= this are treated as pure black background

# --- Adaptive icon framing (Android 8+) -------------------------------------
# Foreground layers are 108dp; launchers show the middle 72dp.  The artwork is
# centred on its minimal enclosing circle and scaled so that circle spans
# FIT_DP, keeping the whole logo inside the visible area on any mask shape.
ADAPTIVE_FIT_DP = 70.0

MASTER_SIZE = 1024
ANDROID_DENSITIES = {  # density -> (legacy icon px, adaptive foreground px)
    "mdpi": (48, 108),
    "hdpi": (72, 162),
    "xhdpi": (96, 216),
    "xxhdpi": (144, 324),
    "xxxhdpi": (192, 432),
}
WINDOWS_ICO_SIZES = (16, 20, 24, 32, 40, 48, 64, 128, 256)
WEB_ICO_SIZES = (16, 32, 48)


def clean_source(src: Image.Image) -> Image.Image:
    """Snap near-black background noise to pure black."""
    a = np.asarray(src.convert("RGB")).copy()
    a[a.max(axis=2) <= BG_THRESHOLD] = 0
    return Image.fromarray(a)


def content_bounds(img: Image.Image) -> tuple[int, int, int, int]:
    ys, xs = np.where(np.asarray(img).max(axis=2) > 24)
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def minimal_enclosing_circle(img: Image.Image) -> tuple[float, float, float]:
    """Smallest circle covering the artwork (used to centre the adaptive logo)."""
    mask = np.asarray(img).max(2) > 24
    inner = np.zeros_like(mask)
    inner[1:-1, 1:-1] = (
        mask[1:-1, 1:-1]
        & mask[:-2, 1:-1]
        & mask[2:, 1:-1]
        & mask[1:-1, :-2]
        & mask[1:-1, 2:]
    )
    by, bx = np.where(mask & ~inner)
    pts = [(float(x), float(y)) for x, y in zip(bx, by)]
    random.Random(42).shuffle(pts)

    def circle2(p, q):
        cx, cy = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
        return cx, cy, ((p[0] - cx) ** 2 + (p[1] - cy) ** 2) ** 0.5

    def circle3(p, q, r):
        ax, ay = p
        bx_, by_ = q
        cx_, cy_ = r
        d = 2 * (ax * (by_ - cy_) + bx_ * (cy_ - ay) + cx_ * (ay - by_))
        if abs(d) < 1e-12:
            return max((circle2(p, q), circle2(p, r), circle2(q, r)), key=lambda c: c[2])
        ux = (
            (ax * ax + ay * ay) * (by_ - cy_)
            + (bx_ * bx_ + by_ * by_) * (cy_ - ay)
            + (cx_ * cx_ + cy_ * cy_) * (ay - by_)
        ) / d
        uy = (
            (ax * ax + ay * ay) * (cx_ - bx_)
            + (bx_ * bx_ + by_ * by_) * (ax - cx_)
            + (cx_ * cx_ + cy_ * cy_) * (bx_ - ax)
        ) / d
        return ux, uy, ((p[0] - ux) ** 2 + (p[1] - uy) ** 2) ** 0.5

    c = (pts[0][0], pts[0][1], 0.0)
    for i, p in enumerate(pts):
        if (p[0] - c[0]) ** 2 + (p[1] - c[1]) ** 2 <= c[2] ** 2 + 1e-7:
            continue
        c = (p[0], p[1], 0.0)
        for j in range(i):
            q = pts[j]
            if (q[0] - c[0]) ** 2 + (q[1] - c[1]) ** 2 <= c[2] ** 2 + 1e-7:
                continue
            c = circle2(p, q)
            for k in range(j):
                s = pts[k]
                if (s[0] - c[0]) ** 2 + (s[1] - c[1]) ** 2 <= c[2] ** 2 + 1e-7:
                    continue
                c = circle3(p, q, s)
    return c


def rounded_mask(size: int, radius_ratio: float = CORNER_RATIO, ss: int = 4) -> Image.Image:
    """Anti-aliased rounded-square alpha mask."""
    big = Image.new("L", (size * ss, size * ss), 0)
    ImageDraw.Draw(big).rounded_rectangle(
        [0, 0, size * ss - 1, size * ss - 1],
        radius=int(round(size * ss * radius_ratio)),
        fill=255,
    )
    return big.resize((size, size), Image.LANCZOS)


class Artwork:
    """Cleaned logo padded with black so it can be framed at any scale."""

    def __init__(self, source: Path):
        raw = np.asarray(Image.open(source).convert("RGB"))
        self.pad = 300
        self.center = content_bounds(Image.fromarray(raw))
        x0, y0, x1, y1 = self.center
        self.tile_cx = (x0 + x1) / 2 + self.pad
        self.tile_cy = (y0 + y1) / 2 + self.pad

        clean = clean_source(Image.fromarray(raw))
        self.rgb = ImageOps.expand(clean, border=self.pad, fill=(0, 0, 0))
        # Premultiplied alpha of the art over its black background: light = opacity.
        alpha = np.where(raw.max(2) > BG_THRESHOLD, raw.max(2), 0).astype(np.uint8)
        self.alpha = ImageOps.expand(Image.fromarray(alpha, "L"), border=self.pad, fill=0)

        mx, my, mr = minimal_enclosing_circle(clean)
        self.mec_cx, self.mec_cy, self.mec_r = mx + self.pad, my + self.pad, mr

    def _box(self, cx: float, cy: float, half: float) -> tuple[float, float, float, float]:
        return (cx - half, cy - half, cx + half, cy + half)

    def tile_rgb(self, size: int, frame_side: float = FRAME_SIDE) -> Image.Image:
        """Opaque square tile: artwork centred with even margins on black."""
        return self.rgb.resize(
            (size, size), Image.LANCZOS, self._box(self.tile_cx, self.tile_cy, frame_side / 2)
        )

    def tile(self, size: int, frame_side: float = FRAME_SIDE) -> Image.Image:
        """Rounded-square app icon tile with transparent corners."""
        img = self.tile_rgb(size, frame_side).convert("RGBA")
        img.putalpha(rounded_mask(size))
        return img

    def adaptive_foreground(self, size: int, fit_dp: float = ADAPTIVE_FIT_DP) -> Image.Image:
        """Transparent 108dp adaptive foreground with the logo centred on its MEC."""
        half = (size / 2.0) * (self.mec_r / (size * (fit_dp / 2.0) / 108.0))
        box = self._box(self.mec_cx, self.mec_cy, half)
        premult = np.asarray(self.rgb.resize((size, size), Image.LANCZOS, box), dtype=np.float32)
        alpha = np.asarray(self.alpha.resize((size, size), Image.LANCZOS, box), dtype=np.float32)
        rgb = np.zeros_like(premult)
        visible = alpha > 0.5
        rgb[visible] = np.clip(premult[visible] * 255.0 / alpha[visible, None], 0, 255)
        out = np.dstack([rgb, alpha]).round().astype(np.uint8)
        return Image.fromarray(out, "RGBA")


# --- ICO writer -------------------------------------------------------------
def _bmp_icon_entry(img: Image.Image) -> bytes:
    """32-bit BGRA DIB + AND mask, the most compatible ICO entry format."""
    w, h = img.size
    arr = np.asarray(img.convert("RGBA"))
    rows = arr[::-1]  # bottom-up
    xor = rows[:, :, [2, 1, 0, 3]].tobytes()
    alpha = rows[:, :, 3]
    row_bytes = ((w + 31) // 32) * 4
    and_mask = bytearray(row_bytes * h)
    for y in range(h):
        base = y * row_bytes
        for x in np.flatnonzero(alpha[y] < 128):
            and_mask[base + x // 8] |= 0x80 >> (x % 8)
    header = struct.pack(
        "<IiiHHIIiiII", 40, w, h * 2, 1, 32, 0, len(xor) + len(and_mask), 0, 0, 0, 0
    )
    return header + xor + bytes(and_mask)


def write_ico(path: Path, images: dict[int, Image.Image]) -> None:
    """Write a multi-resolution .ico (PNG entry for 256 px, DIB entries below)."""
    blobs = []
    for size in sorted(images):
        img = images[size]
        if size >= 256:
            buf = io.BytesIO()
            img.save(buf, "PNG", optimize=True)
            data = buf.getvalue()
        else:
            data = _bmp_icon_entry(img)
        blobs.append((size, data))

    header = struct.pack("<HHH", 0, 1, len(blobs))
    offset = 6 + 16 * len(blobs)
    directory = b""
    for size, data in blobs:
        dim = 0 if size >= 256 else size
        directory += struct.pack("<BBBBHHII", dim, dim, 0, 0, 1, 32, len(data), offset)
        offset += len(data)
    path.write_bytes(header + directory + b"".join(data for _, data in blobs))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    args = parser.parse_args()

    art = Artwork(args.source)

    # In-app brand logo (bundled asset).
    images_dir = ROOT / "assets" / "images"
    images_dir.mkdir(parents=True, exist_ok=True)
    art.tile(MASTER_SIZE).save(images_dir / "app_icon.png", optimize=True)

    # Android launcher icons.
    res = ROOT / "android" / "app" / "src" / "main" / "res"
    for density, (legacy_px, foreground_px) in ANDROID_DENSITIES.items():
        folder = res / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        art.tile(legacy_px).save(folder / "ic_launcher.png", optimize=True)
        art.adaptive_foreground(foreground_px).save(
            folder / "ic_launcher_foreground.png", optimize=True
        )

    # Windows executable / taskbar icon.
    write_ico(
        ROOT / "windows" / "runner" / "resources" / "app_icon.ico",
        {s: art.tile(s) for s in WINDOWS_ICO_SIZES},
    )

    # Web (Netlify landing page).
    public = ROOT / "public"
    public.mkdir(exist_ok=True)
    write_ico(public / "favicon.ico", {s: art.tile(s) for s in WEB_ICO_SIZES})
    art.tile(64).save(public / "favicon.png", optimize=True)
    art.tile_rgb(180).save(public / "apple-touch-icon.png", optimize=True)

    print("Generated app icons from", args.source)


if __name__ == "__main__":
    main()

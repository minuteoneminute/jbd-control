"""Generate iOS icons from the supplied favicon and launch assets from the RONIC logo.

Run from any directory with Python and Pillow. No Android assets are changed.
"""
import json
from pathlib import Path

from PIL import Image, ImageOps


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "app/ios/Runner/Assets.xcassets"


def opaque_artwork(source, size, inset=0):
    canvas = Image.new("RGB", size, "white")
    artwork = ImageOps.contain(
        source, (size[0] - inset * 2, size[1] - inset * 2),
        Image.Resampling.LANCZOS,
    )
    canvas.paste(artwork, ((size[0] - artwork.width) // 2,
                         (size[1] - artwork.height) // 2), artwork)
    return canvas


def main():
    source = Image.open(ROOT / "favicon.png").convert("RGBA")
    folder = ASSETS / "AppIcon.appiconset"
    manifest = json.loads((folder / "Contents.json").read_text(encoding="utf-8"))
    for item in manifest["images"]:
        scale = float(item["scale"].removesuffix("x"))
        size = tuple(round(float(value) * scale) for value in item["size"].split("x"))
        opaque_artwork(source, size).save(folder / item["filename"], optimize=True)

    logo = Image.open(ROOT / "app/assets/ronic-logo.png").convert("RGBA")
    folder = ASSETS / "LaunchImage.imageset"
    for scale, suffix in [(1, ""), (2, "@2x"), (3, "@3x")]:
        opaque_artwork(logo, (200 * scale, 64 * scale), inset=4 * scale).save(
            folder / f"LaunchImage{suffix}.png", optimize=True)
    print("iOS icons and RONIC launch images generated (opaque PNG).")


if __name__ == "__main__":
    main()

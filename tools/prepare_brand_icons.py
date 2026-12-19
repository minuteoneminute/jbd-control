"""Package the supplied favicon as Android icons. Requires Pillow."""
from pathlib import Path
from PIL import Image, ImageOps

root = Path(__file__).resolve().parents[1]
source = Image.open(root / 'favicon.png').convert('RGBA')
resources = root / 'app/android/app/src/main/res'

for density, scale in [('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2),
                       ('xxhdpi', 3), ('xxxhdpi', 4)]:
    folder = resources / f'mipmap-{density}'
    folder.mkdir(parents=True, exist_ok=True)
    for name, canvas_dp, artwork_dp in [('ic_launcher.png', 48, 48),
                                        ('ic_launcher_foreground.png', 108, 72)]:
        edge = round(canvas_dp * scale)
        artwork_edge = round(artwork_dp * scale)
        artwork = ImageOps.contain(source, (artwork_edge, artwork_edge),
                                   Image.Resampling.LANCZOS)
        canvas = Image.new('RGBA', (edge, edge))
        canvas.alpha_composite(artwork,
                               ((edge - artwork.width) // 2,
                                (edge - artwork.height) // 2))
        canvas.save(folder / name, optimize=True)

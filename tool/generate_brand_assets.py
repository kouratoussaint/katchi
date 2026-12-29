"""Produit les déclinaisons du logo KATCHI et les icônes d'application.

Règle : le logo officiel n'est jamais redessiné ni recoloré. Ce script se
limite à découper le fichier officiel et à le poser sur un fond blanc pour les
icônes. Usage, depuis la racine du projet : python3 tool/generate_brand_assets.py
"""

import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
BRANDING = ROOT / "assets/branding"
logo = Image.open(BRANDING / "katchi_logo_officiel.png").convert("RGBA")

# Découpes (gauche, haut, droite, bas) dans l'image officielle de 1536 x 1024.
symbol = logo.crop((196, 64, 1300, 565))
symbol.save(BRANDING / "katchi_symbole.png")
logo.crop((196, 566, 1340, 786)).save(BRANDING / "katchi_nom.png")
# Copies embarquées dans l'application : mêmes points exactement, moins lourdes.
for name in ("symbole", "nom"):
    Image.open(BRANDING / f"katchi_{name}.png").save(
        BRANDING / f"katchi_{name}.webp",
        lossless=True, quality=100, method=6, exact=True,
    )
logo.crop((140, 64, 1382, 857)).save(BRANDING / "katchi_logo_signature.png")


def icon(size, coverage=0.84, background=(255, 255, 255, 255)):
    """Symbole officiel centré sur un carré, `coverage` = part de la largeur."""
    canvas = Image.new("RGBA", (size, size), background)
    width = round(size * coverage)
    height = round(width * symbol.height / symbol.width)
    # Réduction en alpha prémultiplié : évite tout liseré autour du symbole.
    small = symbol.convert("RGBa").resize((width, height), Image.LANCZOS)
    canvas.alpha_composite(
        small.convert("RGBA"), ((size - width) // 2, (size - height) // 2)
    )
    return canvas


# iOS et macOS : tailles lues dans les catalogues générés par Flutter.
for platform in ("ios", "macos"):
    folder = ROOT / platform / "Runner/Assets.xcassets/AppIcon.appiconset"
    for image in json.loads((folder / "Contents.json").read_text())["images"]:
        points = float(image["size"].split("x")[0])
        pixels = round(points * int(image["scale"].rstrip("x")))
        icon(pixels).convert("RGB").save(folder / image["filename"])

# Android : icône classique et icône adaptative (zone sûre de 66 dp sur 108).
res = ROOT / "android/app/src/main/res"
for name, factor in {
    "mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4,
}.items():
    folder = res / f"mipmap-{name}"
    icon(round(48 * factor)).convert("RGB").save(folder / "ic_launcher.png")
    icon(round(108 * factor), 0.58, (0, 0, 0, 0)).save(
        folder / "ic_launcher_foreground.png"
    )

# Windows
icon(256).save(
    ROOT / "windows/runner/resources/app_icon.ico",
    sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)],
)

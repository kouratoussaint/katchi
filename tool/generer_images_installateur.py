"""Images de l'assistant d'installation Windows.

    python3 tool/generer_images_installateur.py
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "windows/installateur"
BLUE, NIGHT, ORANGE = (7, 85, 217), (7, 27, 73), (255, 133, 0)


def tchi():
    image = Image.open(ROOT / "assets/tchi/wave_fixe.webp").convert("RGBA")
    return image.crop(image.getbbox())


def symbol():
    image = Image.open(ROOT / "assets/branding/katchi_symbole.png").convert("RGBA")
    return image.crop(image.getbbox())


def fit(image, width):
    return image.resize((width, round(image.height * width / image.width)), Image.LANCZOS)


def side():
    """Bandeau de gauche, dessiné en grand puis réduit."""
    w, h = 656, 1256
    ramp = Image.linear_gradient("L").resize((w, h))
    image = Image.composite(Image.new("RGB", (w, h), NIGHT), Image.new("RGB", (w, h), BLUE), ramp)
    draw = ImageDraw.Draw(image)
    # Vagues orange, comme sur l'accueil.
    for color, y in (((229, 106, 0), 1080), (ORANGE, 1130)):
        draw.ellipse([-260, y, w + 420, y + 900], fill=color)
    card = Image.new("L", (w, h), 0)
    ImageDraw.Draw(card).rounded_rectangle([88, 110, w - 88, 400], 56, fill=255)
    shade = Image.new("RGB", (w, h), NIGHT)
    image.paste(shade, (0, 14), card.filter(ImageFilter.GaussianBlur(26)).point(lambda v: v * 0.45))
    image.paste((255, 255, 255), (0, 0), card)
    mark = fit(symbol(), 400)
    image.paste(mark, ((w - mark.width) // 2, 255 - mark.height // 2), mark)
    bird = fit(tchi(), 520)
    image.paste(bird, ((w - bird.width) // 2, 1130 - bird.height), bird)
    return image


def corner():
    image = Image.new("RGB", (440, 440), "white")
    mark = fit(symbol(), 420)
    image.paste(mark, (10, (440 - mark.height) // 2), mark)
    return image


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    big, small = side(), corner()
    for scale in (100, 150, 200):
        big.resize((164 * scale // 100, 314 * scale // 100), Image.LANCZOS).save(OUT / f"cote-{scale}.bmp")
        small.resize((55 * scale // 100, 55 * scale // 100), Image.LANCZOS).save(OUT / f"coin-{scale}.bmp")

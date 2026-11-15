import os
import shutil
from PIL import Image, ImageFilter, ImageEnhance, ImageDraw, ImageFont

OUT_DIR = "assets/store_assets"
os.makedirs(OUT_DIR, exist_ok=True)

# 1. Icons
icon_src = Image.open("icon_800x800.png")
icon_512 = icon_src.resize((512, 512), Image.Resampling.LANCZOS)
icon_512.save(os.path.join(OUT_DIR, "icon_512x512.png"), optimize=True)
icon_src.save(os.path.join(OUT_DIR, "icon_800x800.png"), optimize=True)

if os.path.exists("icon_squircle_800x800.png"):
    shutil.copy("icon_squircle_800x800.png", os.path.join(OUT_DIR, "icon_squircle_800x800.png"))
if os.path.exists("icon_squircle_800x800.jpg"):
    shutil.copy("icon_squircle_800x800.jpg", os.path.join(OUT_DIR, "icon_squircle_800x800.jpg"))

print("Icons generated.")

# 2. Helper to fit and crop to target dimensions
def fit_and_crop(img, target_w, target_h):
    w, h = img.size
    aspect = w / h
    target_aspect = target_w / target_h

    if aspect > target_aspect:
        # Image is wider: scale height to target_h, crop sides
        new_h = target_h
        new_w = int(w * (target_h / h))
        resized = img.resize((new_w, new_h), Image.Resampling.LANCZOS)
        left = (new_w - target_w) // 2
        return resized.crop((left, 0, left + target_w, target_h))
    else:
        # Image is taller: scale width to target_w, crop top/bottom
        new_w = target_w
        new_h = int(h * (target_w / w))
        resized = img.resize((new_w, new_h), Image.Resampling.LANCZOS)
        top = (new_h - target_h) // 2
        return resized.crop((0, top, target_w, top + target_h))

# Base gameplay hero capture
hero_img = Image.open("docs/phase12_final_desktop.png")
hangar_img = Image.open("docs/phase12_desktop_hangar.png")
dash_img = Image.open("docs/phase12_dash.png")

# 3. Store covers
# 16:9 1920x1080 Hero Cover
cover_1920 = fit_and_crop(hero_img, 1920, 1080)
# Slightly enhance color and contrast for marketing pop
cover_1920 = ImageEnhance.Color(cover_1920).enhance(1.15)
cover_1920 = ImageEnhance.Contrast(cover_1920).enhance(1.08)
cover_1920.save(os.path.join(OUT_DIR, "cover_16x9_1920x1080.jpg"), quality=92, optimize=True)

# 16:9 1200x630 Social / OpenGraph Banner
cover_1200 = fit_and_crop(cover_1920, 1200, 630)
cover_1200.save(os.path.join(OUT_DIR, "cover_16x9_1200x630.jpg"), quality=92, optimize=True)

# 4:3 1200x900 Card / Thumbnail
cover_4x3 = fit_and_crop(hero_img, 1200, 900)
cover_4x3 = ImageEnhance.Color(cover_4x3).enhance(1.15)
cover_4x3.save(os.path.join(OUT_DIR, "cover_4x3_1200x900.jpg"), quality=92, optimize=True)

# 3:4 600x800 Mobile Store Portrait Banner
cover_portrait = fit_and_crop(hero_img, 600, 800)
cover_portrait = ImageEnhance.Color(cover_portrait).enhance(1.15)
cover_portrait.save(os.path.join(OUT_DIR, "cover_portrait_600x800.jpg"), quality=92, optimize=True)

# 9:16 1080x1920 Mobile Vertical Poster
# Create vertical composition with hero ship at bottom-center and planetary backdrop
cover_vertical = fit_and_crop(hero_img, 1080, 1920)
cover_vertical = ImageEnhance.Color(cover_vertical).enhance(1.18)
cover_vertical.save(os.path.join(OUT_DIR, "cover_vertical_1080x1920.jpg"), quality=92, optimize=True)

print("Covers generated.")

# 4. Showcase Screenshots (1920x1080)
screen_1 = fit_and_crop(hero_img, 1920, 1080)
screen_1.save(os.path.join(OUT_DIR, "screenshot_01_dogfight.jpg"), quality=90, optimize=True)

screen_2 = fit_and_crop(hangar_img, 1920, 1080)
screen_2.save(os.path.join(OUT_DIR, "screenshot_02_hangar.jpg"), quality=90, optimize=True)

screen_3 = fit_and_crop(dash_img, 1920, 1080)
screen_3.save(os.path.join(OUT_DIR, "screenshot_03_evade.jpg"), quality=90, optimize=True)

if os.path.exists("docs/model_previews/gameplay.jpg"):
    alt_gameplay = Image.open("docs/model_previews/gameplay.jpg")
    screen_4 = fit_and_crop(alt_gameplay, 1920, 1080)
    screen_4 = ImageEnhance.Color(screen_4).enhance(1.12)
    screen_4.save(os.path.join(OUT_DIR, "screenshot_04_sector.jpg"), quality=90, optimize=True)

print("Screenshots generated.")

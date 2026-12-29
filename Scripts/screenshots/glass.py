"""Give a glass window its look back.

A window captured alone has plain grey glass, because nothing is behind it. This takes the pixels of the
window from the picture where it stands on its backdrop, and the transparency from the window alone.

Usage: glass.py <window alone> <both together> <x> <y> <width> <height> <out>
"""
import io
import sys
from PIL import Image, ImageCms, ImageFilter

alone, together, x, y, width, height, target = sys.argv[1:]
x, y, width, height = map(int, (x, y, width, height))
window = Image.open(alone)
alpha = window.convert("RGBA").getchannel("A")
# The window alone comes with its shadow around it. Find the solid part.
left, top, right, bottom = alpha.point(lambda a: 255 if a >= 250 else 0).getbbox() or (0, 0, 0, 0)
if window.size == (width, height):
    left = top = 0
elif abs(right - left - width) > 2 or abs(bottom - top - height) > 2:
    sys.exit(f"The window in {alone} is {(right - left, bottom - top)}, expected {(width, height)}")
profile = window.info.get("icc_profile")
rgb = window.convert("RGB")
if profile:
    rgb = ImageCms.profileToProfile(rgb, ImageCms.ImageCmsProfile(io.BytesIO(profile)), ImageCms.createProfile("sRGB"))
scene = Image.open(together).convert("RGB")
if x < 0 or y < 0 or x + width > scene.width or y + height > scene.height:
    sys.exit(f"The window at {(x, y, width, height)} sticks out of its {scene.size} backdrop")
scene = scene.crop((x, y, x + width, y + height))


solid = alpha.crop((left, top, left + width, top + height)).point(lambda a: 255 if a >= 250 else 0).filter(ImageFilter.MinFilter(9))


def detail(image):
    """How many pixels inside the window are part of text, icons and lines."""
    edges = image.convert("L").filter(ImageFilter.FIND_EDGES)
    return sum(edges.histogram(solid)[60:])


# macOS sometimes leaves the window out of the picture. Then only the plain backdrop is there.
if detail(scene) < detail(rgb.crop((left, top, left + width, top + height))) / 4:
    print("The window is missing from the picture", file=sys.stderr)
    sys.exit(3)
# Only the window and its edge. The shadow is see-through and keeps its own colour.
layer = rgb.copy()
layer.paste(scene, (left, top))
rgb.paste(layer, (0, 0), alpha.point(lambda a: 255 if a >= 160 else 0))
rgb.putalpha(alpha)
rgb.save(target)

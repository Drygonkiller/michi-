"""Reproduce Michi's original geometric icon for each native platform."""
from pathlib import Path
import json
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]

def icon(size):
    scale = 4
    image = Image.new('RGB', (size*scale, size*scale), '#dcebb4')
    d = ImageDraw.Draw(image)
    def xy(points): return [(round(x*size*scale), round(y*size*scale)) for x,y in points]
    d.line(xy([(.22,.70),(.22,.35),(.50,.60),(.78,.35),(.78,.70)]), fill='#232923', width=round(size*scale*.085), joint='curve')
    r = size*scale*.054
    x,y=size*scale*.78,size*scale*.22
    d.ellipse((x-r,y-r,x+r,y+r),fill='#bd482a')
    return image.resize((size,size),Image.Resampling.LANCZOS)

for folder,size in {'mdpi':48,'hdpi':72,'xhdpi':96,'xxhdpi':144,'xxxhdpi':192}.items():
    icon(size).save(ROOT/f'android/app/src/main/res/mipmap-{folder}/ic_launcher.png')
icon(32).save(ROOT/'web/favicon.png')
for size in (192,512):
    for suffix in ('','-maskable'):
        icon(size).save(ROOT/f'web/icons/Icon{suffix}-{size}.png')
asset=ROOT/'ios/Runner/Assets.xcassets/AppIcon.appiconset'
for row in json.loads((asset/'Contents.json').read_text())['images']:
    if 'filename' in row:
        size=round(float(row['size'].split('x')[0])*float(row['scale'].rstrip('x')))
        icon(size).save(asset/row['filename'])
print('Original Michi brand icons generated for Android, iOS and web.')

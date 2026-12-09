import math
import itertools
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

Width = 1280
Height = 720
Scale = 3

FontDir = Path('/usr/share/fonts/truetype/dejavu')
out = Path(__file__).resolve().parent

face = Image.new('RGB', (Width*Scale, Height*Scale), '#0a0d12')
d = ImageDraw.Draw(face)  # setup black background

def pos(x, y):
    return (round(x*Scale), round(y*Scale))

def font(size, kind='sans'):
    name = {'sans': 'DejaVuSans.ttf', 'mono': 'DejaVuSansMono.ttf', 'bold': 'DejaVuSans-Bold.ttf'}[kind]
    return ImageFont.truetype(str(FontDir/name), size*Scale)

def label(x, y, text, size, fill, kind='sans'):
    d.text(pos(x,y), text, font=font(size,kind), anchor='mm', fill=fill)

def line(points, color, width):
    d.line([pos(x,y) for x,y in points], fill=color, width=round(width*Scale))

def rounded(x0,y0,x1,y1,rad,fill,outline=None):
    d.rounded_rectangle(
        [pos(x0,y0),pos(x1,y1)],
        radius=rad*Scale,
        fill=fill,
        outline=outline,
        width=Scale
    )

cx, cy, radius = 640, 408, 256

def point(theta, r):
    a = math.radians(theta)
    return (cx + r*math.sin(a), cy - r*math.cos(a))

def tick(theta, start, end, color, width):
    line((point(theta,start),point(theta,end)),color,width)

mid = [point(i/10, radius+1) for i in range(-70,71)]
inside = [point(i/10, radius-36) for i in range(70,-71,-1)]

d.polygon([pos(*q) for q in mid+inside], fill='#10251f')

line([point(i/10,radius) for i in range(-700,701)], '#354454', 1.4)

for cents in range(-100,101,2):
    theta = cents * 0.7

    if cents == 0:
        length, width, color = 26, 3.2, '#7bf3bd'

    elif cents % 20 == 0:
        length, width, color = 21, 2, '#9db7cb'

    elif cents % 10 == 0:
        length, width, color = (
            15, 1.7,
            '#669984' if abs(cents)<=10 else '#6a8298'
        )

    else:
        length, width, color = (
            9, 1.1,
            '#57917d' if abs(cents)<=10 else '#46576a'
        )

    tick(theta, radius-length+9, radius+9, color, width)

    if cents % 20 == 0:
        x,y = point(theta, radius+(39 if abs(cents)==100 else 33))

        label(
            x,y,
            '−'+str(-cents) if cents<0 else '+'+str(cents) if cents>0 else '0',
            15 if cents else 17,
            '#7bf3bd' if cents==0 else '#96acc0',
            'mono'
        )

# loudness meter
label(640, 624, 'MIC LEVEL', 15, '#9eb0bf', 'mono')

for i in range(16):
    left = 324+40*i
    rounded(left,648,left+31,675,3,'#283644')

# donswample the supersampled background to 720p
im = face.resize((Width,Height), Image.Resampling.BOX)

title = Image.new('1',(Width//2, Height//2),0)

title_font = ImageFont.truetype(
    str(FontDir/'DejaVuSans-Bold.ttf'), 23
)

ImageDraw.Draw(title).text(
    (320,23),
    'MOZART',
    font=title_font,
    anchor='mm',
    fill=1,
    stroke_width=0
)

im.paste(
    '#f0f4f8',
    (0,0,Width,Height),
    title.resize(
        (Width,Height),
        Image.Resampling.NEAREST
    ).convert('L')
)

# convert RGB888 to RGB565
def rgb565(c):
    r,g,b = c
    return ((r>>3)<<11) | ((g>>2)<<5) | (b>>3)

# expand RGB565 back to RGB888 for preview
def from565(v):
    r,g,b = v>>11,(v>>5)&63,v&31
    return ((r<<3)|(r>>2),(g<<2)|(g>>4),(b<<3)|(b>>2))

packed = [rgb565(c) for c in im.getdata()]

preview = Image.new('RGB',(Width,Height))
preview.putdata([from565(v) for v in packed])
preview.save(out/'mozart_static_background.png')

# mem file generation
words = []

for value, run in itertools.groupby(packed):
    n = sum(1 for _ in run)

    while n:
        count = min(n,65536)
        words.append(((count-1)<<16) | value)
        n -= count

assert sum((word>>16)+1 for word in words) == Width*Height

(out/'mozart_dial.mem').write_text(''.join(f'{word:08x}\n' for word in words))
print(f'{len(words)} RGB565 runs')
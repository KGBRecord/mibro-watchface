"""Build a face.json from Python. See AGENT_GUIDE.md.

Coordinates are watch pixels (360 x 360); x, y is the centre of an element.
"""
import base64, io, json, math, os, sys
from PIL import Image, ImageDraw, ImageFont

S = 4  # supersampling
HOUR, MINUTE, SECOND, DAY, MONTH, STEPS, KCAL, HEART, SPO2, BATTERY, TEMP, STEPS_PCT, KCAL_PCT, HOUR12 = range(14)
WEEKDAYS = 'SUN MON TUE WED THU FRI SAT'.split()
MONTHS = 'JAN FEB MAR APR MAY JUN JUL AUG SEP OCT NOV DEC'.split()
# ponytail: macOS font by default; set FACE_FONT elsewhere
FONT = os.environ.get('FACE_FONT', '/System/Library/Fonts/HelveticaNeue.ttc')
# 5 x 7 dot letters: one byte per row, bit 4 is the left column
_ROWS = """0:0E11131519110E 1:040C040404040E 2:0E11010204081F 3:1E01010E01011E 4:02060A121F0202 5:1F101E0101110E
6:0608101E11110E 7:1F010204080808 8:0E11110E11110E 9:0E11110F01020C A:0E11111F111111 B:1E11111E11111E
C:0E11101010110E D:1E11111111111E E:1F10101E10101F F:1F10101E101010 G:0E11101711110F H:1111111F111111
I:0E04040404040E J:0702020202120C K:11121418141211 L:1010101010101F M:111B1515111111 N:11111915131111
O:0E11111111110E P:1E11111E101010 Q:0E11111115120D R:1E11111E141211 S:0F10100E01011E T:1F040404040404
U:1111111111110E V:11111111110A04 W:1111111515150A X:11110A040A1111 Y:1111110A040404 Z:1F01020408101F
::00040400040400 .:00000000000C0C %:191A0204080B13 -:0000001F000000"""
_DOTS = {item[0]: item[2:] for item in _ROWS.split()}
_DOTS[' '] = '00' * 7


def color(c):
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) + (255,) if isinstance(c, str) else c


def canvas(w, h, fill=(0, 0, 0, 0)):
    im = Image.new('RGBA', (math.ceil(w) * S, math.ceil(h) * S), color(fill))
    return im, ImageDraw.Draw(im)


def done(im):
    return im.resize((im.width // S, im.height // S), Image.LANCZOS)


def url(im):
    b = io.BytesIO()
    im.save(b, 'PNG')
    return 'data:image/png;base64,' + base64.b64encode(b.getvalue()).decode()


def text(s, size, c='#ffffff', width=None, font=FONT):
    f = ImageFont.truetype(font, size * S)
    w = width or math.ceil(f.getlength(s) / S) + 2
    im, d = canvas(w, math.ceil(size * 1.3))
    d.text((im.width / 2, im.height / 2), s, font=f, fill=color(c), anchor='mm')
    return done(im)


def dots(s, pitch, c='#ffffff', radius=None, width=None):
    """Dot-matrix lettering."""
    radius = radius or pitch * .45
    tw = (len(s) * 6 - 1) * pitch if s else 0
    w = math.ceil(width or tw)
    im, d = canvas(w, 7 * pitch)
    for i, ch in enumerate(s):
        for row, byte in enumerate(bytes.fromhex(_DOTS[ch])):
            for col in range(5):
                if byte >> (4 - col) & 1:
                    x, y = (w - tw) / 2 + (i * 6 + col + .5) * pitch, (row + .5) * pitch
                    d.ellipse([(x - radius) * S, (y - radius) * S, (x + radius) * S, (y + radius) * S], fill=color(c))
    return done(im)


class Face:
    def __init__(self, name, background='#000000'):
        self.name, self.background = name, background
        self.im, self.draw = canvas(360, 360, background)  # self.draw works in watch pixels * S
        self.elements = []

    def paste(self, picture, x, y):
        """Static picture, baked into the background."""
        big = picture.resize((picture.width * S, picture.height * S), Image.LANCZOS)
        self.im.alpha_composite(big, (round((x - picture.width / 2) * S), round((y - picture.height / 2) * S)))

    def disc(self, x, y, r, c):
        self.draw.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=color(c))

    def line(self, a, b, c, width):
        self.draw.line([(a[0] * S, a[1] * S), (b[0] * S, b[1] * S)], fill=color(c), width=round(width * S))
        for x, y in (a, b):
            self.disc(x, y, width / 2, c)

    def number(self, source, glyphs, x, y, digits=2, pad=True, gap=0, suffix=None):
        """glyphs: ten equal-size pictures of 0-9."""
        blank = Image.new('RGBA', glyphs[0].size)
        pictures = list(glyphs) + [blank, blank] + ([suffix] if suffix else [])
        self.elements.append(dict(kind='number', source=source, digits=digits, pad=int(pad), gap=gap, size=20,
                                  glyphs=[url(i) for i in pictures], suffix=bool(suffix), x=x, y=y))

    def words(self, pictures, x, y):
        """7 pictures: weekday (Sunday first), 12: month, 2: AM and PM."""
        assert len(pictures) in (2, 7, 12)
        self.elements.append(dict(kind='weekday', text=' '.join(map(str, range(len(pictures)))),
                                  glyphs=[url(i) for i in pictures], size=20, x=x, y=y))

    def hand(self, source, picture, length, x=180, y=180, tail=0):
        """picture points up; its pivot is length pixels below its top."""
        self.elements.append(dict(kind='hand', source=source, x=x, y=y, length=length, tail=tail,
                                  width=picture.width, data=url(picture)))

    def ring(self, source, x, y, radius, width, c, track, start=0, sweep=360):
        self.elements.append(dict(kind='ring', source=source, x=x, y=y, radius=radius, width=width,
                                  start=start, sweep=sweep, color=c, track=track))

    def image(self, picture, x, y, rise=0):
        """A separate layer; rise: pixels it climbs over an hour."""
        self.elements.append(dict(kind='image', w=picture.width, h=picture.height, x=x, y=y,
                                  rise=rise, data=url(picture)))

    def save(self):
        """Writes face.json next to the script that runs."""
        elements = [dict(kind='background', w=360, h=360, x=180, y=180, data=url(done(self.im)))] + self.elements
        assert len(elements) <= 40, 'at most 40 elements'
        out = os.path.join(os.path.dirname(os.path.abspath(sys.argv[0])), 'face.json')
        with open(out, 'w') as f:
            json.dump(dict(name=self.name, background=self.background, elements=elements), f)
        print(out, len(elements), 'elements')

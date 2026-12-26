# A small original face: the starting point for a new one.
from facekit import *

f = Face('hello')
for i in range(12):
    a = math.radians(i * 30)
    f.disc(180 + 164 * math.sin(a), 180 - 164 * math.cos(a), 4 if i % 3 else 7, '#ff6a3d')
digits = [dots(c, 11) for c in '0123456789']
f.disc(180, 146, 6, '#ffffff')
f.disc(180, 174, 6, '#ffffff')
f.number(HOUR, digits, 105, 160, gap=11)
f.number(MINUTE, digits, 255, 160, gap=11)
f.words([text(d, 30, '#8d877d', 80) for d in WEEKDAYS], 158, 240)
f.number(DAY, [text(c, 30, width=18) for c in '0123456789'], 216, 240)
f.save()

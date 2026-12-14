import sys, importlib.util
spec = importlib.util.spec_from_file_location("h", __import__("os").path.join(__import__("os").path.dirname(__file__), "hero2.py"))
src = open(__import__("os").path.join(__import__("os").path.dirname(__file__), "hero2.py")).read().split("variants=")[0]
ns = {}; exec(src, ns)
from PIL import Image
S = 1024; P = 32          # 32×32 big pixels
def make(mode):
    im = Image.new('RGB', (S, S))
    if mode == 'dark':
        top, bot = (35, 26, 46), (60, 75, 145)
    else:
        top, bot = (109, 85, 176), (246, 160, 90)   # grape → dusk orange
    bands = 8
    for i in range(bands):
        t = i / (bands - 1)
        col = tuple(int(top[k] + (bot[k] - top[k]) * t) for k in range(3))
        im.paste(col, (0, i * S // bands, S, (i + 1) * S // bands + 1))
    def px(x, y, c, n=1):
        im.paste(c, (x * P, y * P, (x + n) * P, (y + 1) * P))
    # stars + moon
    for (x, y) in [(3, 3), (8, 6), (25, 8), (29, 10), (5, 11), (1, 7), (14, 0)]:
        px(x, y, (255, 241, 168))
    for y in range(2, 7):
        for x in range(26, 31):
            if (x - 28) ** 2 + (y - 4) ** 2 <= 5: px(x, y, (255, 217, 125))
    # ground
    for x in range(32):
        px(x, 28, (116, 199, 127)); px(x, 29, (63, 138, 92))
        for y in range(30, 32): px(x, y, (95, 59, 44))
        if x % 3 == 0: px(x, 27, (63, 138, 92))
    # hero (spiky + headphones), 1 sprite px = 1 big px, standing on the grass
    g = ns['base'](); ns['hair'](g, 'spiky'); ns['headphones'](g); g = ns['outline'](g)
    ox, oy = 3, 28 - 27   # boots row 26 sits on grass row 28 → oy=1... use scale 1
    for y in range(ns['H']):
        for x in range(ns['W']):
            c = g[y][x]
            if c != '.' and 0 <= y + oy < 32:
                px(x + ox, y + oy, ns['PAL'][c])
    return im
make('light').save('AppIcon.png'); make('dark').save('AppIcon-dark.png')
prev = Image.new('RGB', (420, 210), (255, 255, 255))
prev.paste(make('light').resize((200, 200), Image.NEAREST), (5, 5)); prev.paste(make('dark').resize((200, 200), Image.NEAREST), (215, 5))
prev.save('preview.png'); print('ok')

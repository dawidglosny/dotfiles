"""Wycina postać z jednolitego tła i zapisuje ją jako naklejkę (PNG z przezroczystym tłem).

    python3 wezterm/stickers/cut.py obrazek.png wezterm/stickers/nowa.png

Kolor tła jest brany z pasów przy górnej i bocznych krawędziach, a tło usuwane wypełnianiem od krawędzi,
więc kolor tła w środku postaci (np. oczy podobne do tła) zostaje. Działa dla grafik na jednolitym albo lekko
teksturowanym tle, nie dla zdjęć. Obrazek z przezroczystym już tłem jest tylko przycinany i zmniejszany. Bez zewnętrznych bibliotek: czyta i zapisuje PNG samodzielnie (RGB i RGBA, 8 bit).
Plik zapisany w wezterm/stickers/ od razu pojawia się w :Sticker w Neovimie.
"""
import collections
import struct
import sys
import zlib

HARD, SOFT = 38, 70  # odległość od koloru tła: poniżej HARD to tło, między HARD a SOFT półprzezroczysta krawędź
MAX_SIZE = 450  # dłuższy bok wyniku; większe obrazki są zmniejszane


def read_png(path):
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        sys.exit(f"{path}: to nie jest PNG")
    pos, idat = 8, b""
    while pos < len(data):
        n, typ = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        if typ == b"IHDR":
            w, h, depth, ctype, _, _, interlace = struct.unpack(">IIBBBBB", body)
            if depth != 8 or ctype not in (2, 6) or interlace:
                sys.exit(f"{path}: obsługiwane są tylko PNG RGB/RGBA 8 bit bez przeplotu "
                         "(inne najpierw przekonwertuj, np. `sips -s format png` na macOS)")
        elif typ == b"IDAT":
            idat += body
        pos += 12 + n
    bpp = 4 if ctype == 6 else 3
    raw, stride = zlib.decompress(idat), w * bpp
    rows, prev, i = [], bytearray(stride), 0
    for _ in range(h):
        f, line = raw[i], bytearray(raw[i + 1:i + 1 + stride])
        i += 1 + stride
        for x in range(stride):
            a = line[x - bpp] if x >= bpp else 0
            b = prev[x]
            c = prev[x - bpp] if x >= bpp else 0
            if f == 1:
                line[x] = (line[x] + a) & 255
            elif f == 2:
                line[x] = (line[x] + b) & 255
            elif f == 3:
                line[x] = (line[x] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line)
        prev = line
    if bpp == 3:
        rows = [bytearray(b"".join(bytes(r[x:x + 3]) + b"\xff" for x in range(0, stride, 3))) for r in rows]
    return w, h, rows


def write_png(path, w, h, rows):
    raw = b"".join(b"\x00" + bytes(r) for r in rows)

    def chunk(t, b):
        return struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b))

    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def background_color(w, h, rows):
    # Mediana z pasów 3-8 px od góry i boków: z pominięciem samej krawędzi, gdzie bywają linie po zrzucie ekranu
    samples = []
    for y in range(3, 9):
        samples += [tuple(rows[y][x * 4:x * 4 + 3]) for x in range(3, w - 3, 4)]
    for y in range(3, h - 3, 4):
        for x in list(range(3, 9)) + list(range(w - 9, w - 3)):
            samples.append(tuple(rows[y][x * 4:x * 4 + 3]))
    return tuple(sorted(s[c] for s in samples)[len(samples) // 2] for c in range(3))


def has_transparent_border(w, h, rows):
    # Obrazek już jest naklejką (np. PNG z internetu z przezroczystym tłem), gdy prawie cała ramka ma alfę 0
    border = [rows[y][x * 4 + 3] for x in range(w) for y in (0, h - 1)] + [rows[y][x * 4 + 3] for y in range(h) for x in (0, w - 1)]
    return sum(a == 0 for a in border) > 0.9 * len(border)


def crop(w, h, rows):
    # Przycięcie do nieprzezroczystych pikseli
    ys = [y for y in range(h) if any(rows[y][x * 4 + 3] for x in range(w))]
    xs = [x for x in range(w) if any(rows[y][x * 4 + 3] for y in ys)]
    if not ys:
        sys.exit("Nie zostało nic poza tłem: tło nie jest jednolite albo postać ma kolor tła")
    minx, maxx, miny, maxy = xs[0], xs[-1], ys[0], ys[-1]
    return [r[minx * 4:(maxx + 1) * 4] for r in rows[miny:maxy + 1]], maxx - minx + 1, maxy - miny + 1


def cut(w, h, rows, bg_color):
    def dist(x, y):
        r, i = rows[y], x * 4
        return sum((r[i + c] - bg_color[c]) ** 2 for c in range(3)) ** 0.5

    # Wypełnianie od krawędzi. Ramka (2 px u góry i z boków, 1 px na dole) zawsze jest tłem,
    # bo zrzuty ekranu mają tam często jasne linie; na dole bywa ucięta postać, więc tylko 1 px.
    bg = bytearray(w * h)
    q = collections.deque([(x, y) for x in range(w) for y in (0, h - 1)] + [(x, y) for y in range(h) for x in (0, w - 1)])
    while q:
        x, y = q.popleft()
        k = y * w + x
        frame = x < 2 or x >= w - 2 or y < 2 or y >= h - 1
        if bg[k] or (not frame and dist(x, y) >= HARD):
            continue
        bg[k] = 1
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < h and not bg[ny * w + nx]:
                q.append((nx, ny))

    # Tło przezroczyste, piksele postaci przy tle częściowo przezroczyste według podobieństwa do tła
    for y in range(h):
        r = rows[y]
        for x in range(w):
            if bg[y * w + x]:
                r[x * 4 + 3] = 0
                continue
            edge = any(0 <= nx < w and 0 <= ny < h and bg[ny * w + nx]
                       for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
            if edge:
                d = dist(x, y)
                r[x * 4 + 3] = 255 if d >= SOFT else max(0, int(255 * (d - HARD) / (SOFT - HARD)))


def shrink(rows, w, h):
    # Zmniejszenie o całkowitą krotność, średnia z kwadratu k x k ważona alfą (bez ciemnych obwódek)
    k = -(-max(w, h) // MAX_SIZE)
    if k <= 1:
        return rows, w, h
    ow, oh = w // k, h // k
    out = []
    for y in range(oh):
        line = bytearray(ow * 4)
        for x in range(ow):
            acc, asum = [0, 0, 0], 0
            for dy in range(k):
                p = rows[y * k + dy]
                for dx in range(k):
                    i = (x * k + dx) * 4
                    a = p[i + 3]
                    asum += a
                    for c in range(3):
                        acc[c] += p[i + c] * a
            for c in range(3):
                line[x * 4 + c] = acc[c] // asum if asum else 0
            line[x * 4 + 3] = asum // (k * k)
        out.append(line)
    return out, ow, oh


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, dst = sys.argv[1], sys.argv[2]
    w, h, rows = read_png(src)
    if has_transparent_border(w, h, rows):
        print("tło już przezroczyste: tylko przycinanie i zmniejszanie")
    else:
        bg_color = background_color(w, h, rows)
        print("kolor tła: #%02x%02x%02x" % bg_color)
        cut(w, h, rows, bg_color)
    rows, w, h = crop(w, h, rows)
    rows, w, h = shrink(rows, w, h)
    write_png(dst, w, h, rows)
    print(f"zapisano {dst}: {w}x{h}")
    print("wybór w Neovimie: :Sticker")


if __name__ == "__main__":
    main()

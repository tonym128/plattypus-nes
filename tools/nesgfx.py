"""Shared asset helpers for the NROM kit: tiles, font, CHR, nametables (RLE),
palettes, and the music / sound-effect compiler that writes gen/sound.inc.

Tiles are drawn as 8 strings of 8 characters: '.' or '0' = colour 0, '1'-'3'.
"""
import os

# ----------------------------------------------------------------------------- tiles
def tile(rows):
    assert len(rows) == 8 and all(len(r) == 8 for r in rows), rows
    p0, p1 = [], []
    for r in rows:
        b0 = b1 = 0
        for i, ch in enumerate(r):
            v = 0 if ch in ".0" else int(ch)
            b0 |= (v & 1) << (7 - i)
            b1 |= ((v >> 1) & 1) << (7 - i)
        p0.append(b0)
        p1.append(b1)
    return bytes(p0 + p1)


def split16(rows16):
    """16x16 art -> [TL, TR, BL, BR] 8x8 row lists"""
    assert len(rows16) == 16 and all(len(r) == 16 for r in rows16), rows16
    return [[r[:8] for r in rows16[:8]], [r[8:] for r in rows16[:8]],
            [r[:8] for r in rows16[8:]], [r[8:] for r in rows16[8:]]]


def quads(rows16):
    return b"".join(tile(t) for t in split16(rows16))


def grid(rows, w, h):
    """(w*8)x(h*8) art -> list of 8x8 tiles, row-major"""
    assert len(rows) == h * 8 and all(len(r) == w * 8 for r in rows), (len(rows), [len(r) for r in rows])
    out = []
    for ty in range(h):
        for tx in range(w):
            out.append([r[tx * 8:tx * 8 + 8] for r in rows[ty * 8:ty * 8 + 8]])
    return out


def over(base, top):
    return ["".join(t if t != "." else b for b, t in zip(br, tr)) for br, tr in zip(base, top)]


def recolor(rows, mapping):
    return ["".join(mapping.get(c, c) for c in r) for r in rows]


def hflip(rows):
    return [r[::-1] for r in rows]


def vflip(rows):
    return rows[::-1]


def mirror(left):
    return [r + r[::-1] for r in left]


SOLID = ["11111111"] * 8
EMPTY = ["........"] * 8


def solid(c):
    return [str(c) * 8] * 8


# ----------------------------------------------------------------------------- font
FONT = {
    " ": [""] * 7,
    "!": ["..#..", "..#..", "..#..", "..#..", "..#..", ".....", "..#.."],
    "&": [".....", ".#.#.", "#####", "#####", ".###.", "..#..", "....."],   # heart
    "'": ["..#..", "..#..", ".#...", ".....", ".....", ".....", "....."],
    "*": [".....", "..#..", "#.#.#", ".###.", "#.#.#", "..#..", "....."],
    "+": [".....", "..#..", "..#..", "#####", "..#..", "..#..", "....."],
    ",": [".....", ".....", ".....", ".....", ".....", "..#..", ".#..."],
    "-": [".....", ".....", ".....", "#####", ".....", ".....", "....."],
    ".": [".....", ".....", ".....", ".....", ".....", ".....", "..#.."],
    "/": ["....#", "....#", "...#.", "..#..", ".#...", "#....", "#...."],
    ":": [".....", "..#..", ".....", ".....", ".....", "..#..", "....."],
    "<": ["...#.", "..#..", ".#...", "#....", ".#...", "..#..", "...#."],
    "=": [".....", ".....", "#####", ".....", "#####", ".....", "....."],
    ">": [".#...", "..#..", "...#.", "....#", "...#.", "..#..", ".#..."],
    "?": [".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#.."],
    "0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
    "1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
    "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
    "3": ["#####", "...#.", "..#..", "...#.", "....#", "#...#", ".###."],
    "4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
    "5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
    "6": ["..##.", ".#...", "#....", "####.", "#...#", "#...#", ".###."],
    "7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
    "8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
    "9": [".###.", "#...#", "#...#", ".####", "....#", "...#.", ".##.."],
    "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
    "C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
    "D": ["###..", "#..#.", "#...#", "#...#", "#...#", "#..#.", "###.."],
    "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
    "F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
    "G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".####"],
    "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "I": [".###.", "..#..", "..#..", "..#..", "..#..", "..#..", ".###."],
    "J": ["..###", "...#.", "...#.", "...#.", "...#.", "#..#.", ".##.."],
    "K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
    "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
    "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
    "N": ["#...#", "#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#"],
    "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
    "Q": [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"],
    "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
    "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    "U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
    "W": ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "#.#.#", ".#.#."],
    "X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
    "Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
    "Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
}


def glyph(rows5, color=3, shadow=None):
    rows = []
    for i in range(8):
        r = rows5[i] if i < len(rows5) and rows5[i] else "....."
        rows.append("." + r.replace("#", str(color)) + "..")
    if shadow is not None:   # drop shadow one pixel down-right
        sh = [["."] * 8 for _ in range(8)]
        for y in range(8):
            for x in range(8):
                if rows[y][x] != "." and y < 7 and x < 7:
                    sh[y + 1][x + 1] = str(shadow)
        rows = over(["".join(r) for r in sh], rows)
    return rows


# ----------------------------------------------------------------------------- CHR
class Chr:
    """Two 4KB pattern tables. Font goes at its ASCII codes in both (unless told not to)."""

    def __init__(self, font_bg=True, font_spr=True, font_color=3, font_shadow=None):
        self.t = [[None] * 256, [None] * 256]
        if font_bg or font_spr:
            for ch, g in FONT.items():
                data = tile(glyph(g, font_color, font_shadow))
                if font_bg:
                    self.t[0][ord(ch)] = data
                if font_spr:
                    self.t[1][ord(ch)] = data
        self.next = [0x60, 0x60]
        self.names = {}

    def put(self, table, index, rows):
        assert self.t[table][index] is None or index == 0, (table, hex(index))
        self.t[table][index] = tile(rows)

    def add(self, table, name, tiles, align=1):
        """append tiles (list of 8x8 row lists) after the font; returns first index"""
        n = self.next[table]
        while n % align:
            n += 1
        while any(self.t[table][n + i] is not None for i in range(len(tiles))):
            n += 1
        for i, rows in enumerate(tiles):
            self.t[table][n + i] = tile(rows)
        self.next[table] = n + len(tiles)
        assert self.next[table] <= 256, f"pattern table {table} full at {name}"
        self.names[(table, name)] = n
        return n

    def add16(self, table, name, rows16):
        return self.add(table, name, split16(rows16))

    def bytes(self):
        out = b""
        for tbl in self.t:
            for d in tbl:
                out += d if d is not None else bytes(16)
        return out

    def used(self, table):
        return sum(1 for d in self.t[table] if d is not None)


# ----------------------------------------------------------------------------- nametables
def rle(data):
    """kit RLE: c<$80 -> c+1 literals; $80<=c<$FF -> next byte (c-$7E) times; $FF end"""
    out, i, lit = bytearray(), 0, bytearray()

    def flush():
        while lit:
            chunk = lit[:128]
            out.append(len(chunk) - 1)
            out.extend(chunk)
            del lit[:128]

    while i < len(data):
        j = i
        while j < len(data) and data[j] == data[i] and j - i < 128:
            j += 1
        if j - i >= 3:
            flush()
            out.append(0x7E + (j - i))
            out.append(data[i])
            i = j
        else:
            lit.append(data[i])
            i += 1
    flush()
    out.append(0xFF)
    return bytes(out)


def attr_bytes(pal):
    """pal: 15x16 list of palette numbers per 16x16 cell -> 64 attribute bytes"""
    out = bytearray(64)
    for ay in range(8):
        for ax in range(8):
            v = 0
            for q, (dy, dx) in enumerate(((0, 0), (0, 1), (1, 0), (1, 1))):
                y, x = ay * 2 + dy, ax * 2 + dx
                p = pal[y][x] if y < 15 else 0
                v |= (p & 3) << (q * 2)
            out[ay * 8 + ax] = v
    return bytes(out)


def text_row(s, width=32):
    s = s[:width]
    return [ord(c) for c in s.ljust(width)]


def centered(s, width=32):
    pad = (width - len(s)) // 2
    return " " * pad + s


# ----------------------------------------------------------------------------- output
def asm_bytes(name, data, per=16):
    lines = [f"{name}:"] if name else []
    for i in range(0, len(data), per):
        lines.append("    .byte " + ",".join(f"${b:02X}" for b in data[i:i + per]))
    if not data:
        lines.append("    ; (empty)")
    return "\n".join(lines) + "\n"


def asm_table(name, values, per=16):
    return asm_bytes(name, bytes(v & 0xFF for v in values), per)


def write(path, text_or_bytes):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    mode = "wb" if isinstance(text_or_bytes, (bytes, bytearray)) else "w"
    with open(path, mode) as f:
        f.write(text_or_bytes)


# ----------------------------------------------------------------------------- sound
NOTE_NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
CPU = 1789773


def note_index(name):
    """'C2' -> 1 ... 'B7' -> 72. Accepts 'Db4' style flats."""
    flats = {"Db": "C#", "Eb": "D#", "Gb": "F#", "Ab": "G#", "Bb": "A#"}
    n, o = name[:-1], int(name[-1])
    n = flats.get(n, n)
    return (o - 2) * 12 + NOTE_NAMES.index(n) + 1


def note_tables():
    lo, hi = [0], [0]
    for i in range(1, 73):
        semis = i - 1 + 24 - 9 - 48   # semitones from A4: C2 is 33 below... computed below
        freq = 440.0 * 2 ** ((i - 1 - (4 - 2) * 12 - 9) / 12)
        p = round(CPU / (16 * freq) - 1)
        p = max(8, min(0x7FF, p))
        lo.append(p & 0xFF)
        hi.append(p >> 8)
    return lo, hi


def parse_track(text, unit=8):
    """'C4 E4 G4:2 - R:4' -> [(note, frames)]. ':n' = n units, '-' extends the last note."""
    out = []
    for tok in text.split():
        if tok == "|":
            continue
        if tok == "-":
            n, f = out[-1]
            out[-1] = (n, f + unit)
            continue
        if ":" in tok:
            name, mul = tok.split(":")
            frames = round(float(mul) * unit)
        else:
            name, frames = tok, unit
        n = 0 if name in ("R", "r", ".") else note_index(name)
        while frames > 255:
            out.append((n, 255))
            frames -= 255
            n = n if n == 0 else n
        out.append((n, frames))
    return out


class Sound:
    def __init__(self):
        self.songs = []     # (name, inst0, inst1, mel, bass, loop)
        self.sfx = []       # (name, channel, steps)

    def song(self, name, melody, bass, unit=8, pulse=0x86, tri=0xFF, loop=True, transpose_bass=0):
        mel = parse_track(melody, unit)
        bas = parse_track(bass, unit)
        if transpose_bass:
            bas = [(n + transpose_bass if n else 0, f) for n, f in bas]
        self.songs.append((name, pulse, tri, mel, bas, loop))

    def pulse_sfx(self, name, steps):
        """steps: (frames, duty 0-3, volume 0-15, period) -> pulse 1"""
        out = []
        for frames, duty, vol, period in steps:
            period = max(8, min(0x7FF, int(period)))
            out.append((frames, (duty << 6) | 0x30 | vol, period & 0xFF, (period >> 8) | 0x08))
        self.sfx.append((name, 0, out))

    def noise_sfx(self, name, steps):
        """steps: (frames, volume, period 0-15, mode 0/1)"""
        out = [(f, 0x30 | v, (m << 7) | p, 0x08) for f, v, p, m in steps]
        self.sfx.append((name, 1, out))

    def sweep(self, name, frames, p0, p1, vol0=12, vol1=2, duty=2):
        steps = []
        for i in range(frames):
            t = i / max(1, frames - 1)
            steps.append((1, duty, round(vol0 + (vol1 - vol0) * t), p0 + (p1 - p0) * t))
        self.pulse_sfx(name, steps)

    def notes_sfx(self, name, notes, frames=4, vol=10, duty=2, decay=True):
        lo, hi = note_tables()
        steps = []
        for k, nm in enumerate(notes):
            i = note_index(nm)
            p = lo[i] | (hi[i] << 8)
            for f in range(frames):
                v = max(1, vol - (f * 2 if decay else 0))
                steps.append((1, duty, v, p))
        self.pulse_sfx(name, steps)

    def emit(self):
        lo, hi = note_tables()
        s = "; generated by tools/nesgfx.py - do not edit\n"
        s += asm_table("note_lo", lo) + asm_table("note_hi", hi)
        for i, (name, *_r) in enumerate(self.songs):
            s += f"SONG_{name.upper()} = {i}\n"
        for i, (name, *_r) in enumerate(self.sfx):
            s += f"SFX_{name.upper()} = {i}\n"
        if not self.songs:
            self.songs.append(("none", 0x30, 0x80, [(0, 1)], [(0, 1)], False))
        for key, idx in (("mel", 3), ("bass", 4)):
            pass
        s += "song_inst0: .byte " + ",".join(f"${x[1]:02X}" for x in self.songs) + "\n"
        s += "song_inst1: .byte " + ",".join(f"${x[2]:02X}" for x in self.songs) + "\n"
        for key in ("mel", "bass"):
            s += f"song_{key}_lo: .byte " + ",".join(f"<song_{x[0]}_{key}" for x in self.songs) + "\n"
            s += f"song_{key}_hi: .byte " + ",".join(f">song_{x[0]}_{key}" for x in self.songs) + "\n"
        for name, _a, _b, mel, bas, loop in self.songs:
            for key, tr in (("mel", mel), ("bass", bas)):
                data = []
                for n, f in tr:
                    data += [n, f]
                data.append(0xFF if loop else 0xFE)
                s += asm_bytes(f"song_{name}_{key}", bytes(data))
        if not self.sfx:
            self.sfx.append(("none", 0, []))
        s += "sfx_chan: .byte " + ",".join(str(c) for _, c, _ in self.sfx) + "\n"
        s += "sfx_lo: .byte " + ",".join(f"<sfxdata_{n}" for n, _, _ in self.sfx) + "\n"
        s += "sfx_hi: .byte " + ",".join(f">sfxdata_{n}" for n, _, _ in self.sfx) + "\n"
        for name, _c, steps in self.sfx:
            data = []
            for st in steps:
                data += list(st)
            data.append(0)
            s += asm_bytes(f"sfxdata_{name}", bytes(data))
        return s


# ----------------------------------------------------------------------------- palettes
def pal32(bg, spr):
    """bg, spr: 4 lists of 4 colours each (first colour of bg[0] is the backdrop)"""
    out = []
    for group in (bg, spr):
        for p in group:
            assert len(p) == 4
            out += p
    out[16] = out[0]
    return bytes(out)

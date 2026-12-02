#!/usr/bin/env python3
"""
Generator papan nama ruangan 3D (.glb) untuk game project.

Cara pakai:
  1. Edit rooms.txt  -> satu baris per ruangan, format:  JUDUL | SUBJUDUL
  2. (opsional) taruh logo kamu sebagai logo.png di folder ini
  3. python3 make_signs.py
  Hasil ada di folder out/ : <nama>.glb, <nama>.png (tekstur), dan _preview.png
"""
import json, re, struct, io, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = Path(__file__).parent
OUT = HERE / "out"
ROOMS_FILE = HERE / "rooms.txt"
LOGO_FILE = HERE / "logo.png"          # opsional

# ---- ukuran papan (meter) ----
W, H, D = 0.60, 0.17, 0.015            # lebar, tinggi, tebal
FRAME_T, FRAME_H = 0.008, 0.004        # tebal & tinggi (timbul) bingkai emas
TEX_W = 2048
TEX_H = round(TEX_W * H / W)

# ---- warna ----
BLACK = (10, 10, 10)
GOLD_LIGHT = (246, 226, 150)
GOLD_MID = (212, 175, 55)
GOLD_DARK = (139, 105, 20)

FONT_PATHS = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf",
]


def load_font(size):
    for p in FONT_PATHS:
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def gold_gradient(size):
    """Gradien emas vertikal: terang - gelap - terang."""
    w, h = size
    t = np.linspace(0, 1, h)[:, None]
    stops = np.array([GOLD_LIGHT, GOLD_MID, GOLD_DARK, GOLD_MID, GOLD_LIGHT], float)
    pos = np.linspace(0, 1, len(stops))
    cols = np.stack([np.interp(t[:, 0], pos, stops[:, i]) for i in range(3)], axis=1)
    arr = np.repeat(cols[:, None, :], w, axis=1).astype(np.uint8)
    return Image.fromarray(arr, "RGB")


def draw_gold_text(img, text, box, max_size, min_size=20):
    """Gambar teks emas, otomatis diperkecil supaya muat di dalam box (x0,y0,x1,y1)."""
    x0, y0, x1, y1 = box
    bw, bh = x1 - x0, y1 - y0
    size = max_size
    while size > min_size:
        font = load_font(size)
        l, t, r, b = font.getbbox(text)
        if (r - l) <= bw and (b - t) <= bh:
            break
        size -= 2
    font = load_font(size)
    l, t, r, b = font.getbbox(text)
    tx = x0 + (bw - (r - l)) // 2 - l
    ty = y0 + (bh - (b - t)) // 2 - t
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).text((tx, ty), text, font=font, fill=255)
    grad = gold_gradient(img.size)
    img.paste(grad, (0, 0), mask)


def make_texture(title, subtitle):
    img = Image.new("RGB", (TEX_W, TEX_H), BLACK)
    d = ImageDraw.Draw(img)
    pad = int(TEX_H * 0.09)
    line = max(4, TEX_H // 70)

    # garis bingkai tipis (di dalam bingkai 3D)
    d.rectangle([pad, pad, TEX_W - pad, TEX_H - pad], outline=GOLD_MID, width=line)

    # pembagi: kolom logo | kolom teks
    logo_w = int(TEX_W * 0.22)
    xdiv = pad + logo_w
    d.line([(xdiv, pad), (xdiv, TEX_H - pad)], fill=GOLD_MID, width=line)

    # pembagi horizontal: judul / subjudul
    ydiv = int(TEX_H * 0.68)
    d.line([(xdiv, ydiv), (TEX_W - pad, ydiv)], fill=GOLD_MID, width=line)

    # slot logo
    lcx, lcy = pad + logo_w // 2, TEX_H // 2
    lsize = int(min(logo_w, TEX_H - 2 * pad) * 0.78)
    if LOGO_FILE.exists():
        logo = Image.open(LOGO_FILE).convert("RGBA")
        logo.thumbnail((lsize, lsize))
        img.paste(logo, (lcx - logo.width // 2, lcy - logo.height // 2), logo)
    else:
        r = lsize // 2
        d.ellipse([lcx - r, lcy - r, lcx + r, lcy + r], outline=GOLD_DARK, width=line)
        f = load_font(int(lsize * 0.2))
        l, t, rr, b = f.getbbox("LOGO")
        d.text((lcx - (rr - l) // 2 - l, lcy - (b - t) // 2 - t), "LOGO", font=f, fill=GOLD_DARK)

    margin = int(TEX_W * 0.02)
    draw_gold_text(img, title.upper(),
                   (xdiv + margin, pad + margin, TEX_W - pad - margin, ydiv - margin // 2),
                   max_size=int(TEX_H * 0.55))
    draw_gold_text(img, subtitle.upper(),
                   (xdiv + margin, ydiv + margin // 2, TEX_W - pad - margin, TEX_H - pad - margin // 2),
                   max_size=int(TEX_H * 0.2))
    return img


# ------------------------------------------------------------------ geometry
def box(cx, cy, cz, sx, sy, sz, skip_front=False):
    """Kotak dengan normal per-sisi. Mengembalikan (pos, normal, idx)."""
    hx, hy, hz = sx / 2, sy / 2, sz / 2
    faces = [  # (normal, 4 sudut berlawanan jarum jam dilihat dari luar)
        ((0, 0, 1), [(-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz)]),
        ((0, 0, -1), [(hx, -hy, -hz), (-hx, -hy, -hz), (-hx, hy, -hz), (hx, hy, -hz)]),
        ((1, 0, 0), [(hx, -hy, hz), (hx, -hy, -hz), (hx, hy, -hz), (hx, hy, hz)]),
        ((-1, 0, 0), [(-hx, -hy, -hz), (-hx, -hy, hz), (-hx, hy, hz), (-hx, hy, -hz)]),
        ((0, 1, 0), [(-hx, hy, hz), (hx, hy, hz), (hx, hy, -hz), (-hx, hy, -hz)]),
        ((0, -1, 0), [(-hx, -hy, -hz), (hx, -hy, -hz), (hx, -hy, hz), (-hx, -hy, hz)]),
    ]
    pos, nor, idx = [], [], []
    for i, (n, cs) in enumerate(faces):
        if skip_front and i == 0:
            continue
        b = len(pos)
        for c in cs:
            pos.append((c[0] + cx, c[1] + cy, c[2] + cz))
            nor.append(n)
        idx += [b, b + 1, b + 2, b, b + 2, b + 3]
    return pos, nor, idx


def merge(parts):
    pos, nor, idx = [], [], []
    for p, n, i in parts:
        b = len(pos)
        pos += p
        nor += n
        idx += [k + b for k in i]
    return (np.array(pos, np.float32), np.array(nor, np.float32), np.array(idx, np.uint16))


def build_glb(png_bytes, name):
    # 1) badan papan hitam (tanpa sisi depan)
    body = merge([box(0, 0, 0, W, H, D, skip_front=True)])
    # 2) bidang depan bertekstur
    z = D / 2
    fp = np.array([(-W/2, -H/2, z), (W/2, -H/2, z), (W/2, H/2, z), (-W/2, H/2, z)], np.float32)
    fn = np.array([(0, 0, 1)] * 4, np.float32)
    fuv = np.array([(0, 1), (1, 1), (1, 0), (0, 0)], np.float32)
    fi = np.array([0, 1, 2, 0, 2, 3], np.uint16)
    # 3) bingkai emas timbul
    zc = D / 2 + FRAME_H / 2
    t = FRAME_T
    frame = merge([
        box(0, H/2 - t/2, zc, W, t, FRAME_H),
        box(0, -H/2 + t/2, zc, W, t, FRAME_H),
        box(-W/2 + t/2, 0, zc, t, H - 2*t, FRAME_H),
        box(W/2 - t/2, 0, zc, t, H - 2*t, FRAME_H),
    ])

    blob = bytearray()
    views, accs = [], []

    def add(arr, target=None, minmax=False, comp=5126, typ="VEC3"):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": arr.nbytes,
                      **({"target": target} if target else {})})
        blob.extend(arr.tobytes())
        a = {"bufferView": len(views) - 1, "componentType": comp, "count": int(arr.shape[0]), "type": typ}
        if minmax:
            a["min"] = arr.min(axis=0).tolist()
            a["max"] = arr.max(axis=0).tolist()
        accs.append(a)
        return len(accs) - 1

    b_p = add(body[0], 34962, True); b_n = add(body[1], 34962); b_i = add(body[2], 34963, comp=5123, typ="SCALAR")
    f_p = add(fp, 34962, True); f_n = add(fn, 34962); f_u = add(fuv, 34962, typ="VEC2"); f_i = add(fi, 34963, comp=5123, typ="SCALAR")
    g_p = add(frame[0], 34962, True); g_n = add(frame[1], 34962); g_i = add(frame[2], 34963, comp=5123, typ="SCALAR")

    while len(blob) % 4:
        blob.append(0)
    views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(png_bytes)})
    img_view = len(views) - 1
    blob.extend(png_bytes)

    gltf = {
        "asset": {"version": "2.0", "generator": "make_signs.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"name": name, "mesh": 0}],
        "meshes": [{"name": name, "primitives": [
            {"attributes": {"POSITION": b_p, "NORMAL": b_n}, "indices": b_i, "material": 0},
            {"attributes": {"POSITION": f_p, "NORMAL": f_n, "TEXCOORD_0": f_u}, "indices": f_i, "material": 1},
            {"attributes": {"POSITION": g_p, "NORMAL": g_n}, "indices": g_i, "material": 2},
        ]}],
        "materials": [
            {"name": "plat_hitam", "pbrMetallicRoughness": {"baseColorFactor": [0.03, 0.03, 0.03, 1], "metallicFactor": 0.0, "roughnessFactor": 0.6}},
            {"name": "muka_papan", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.45}},
            {"name": "emas", "pbrMetallicRoughness": {"baseColorFactor": [0.83, 0.69, 0.22, 1], "metallicFactor": 1.0, "roughnessFactor": 0.3}},
        ],
        "textures": [{"source": 0, "sampler": 0}],
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}],
        "images": [{"bufferView": img_view, "mimeType": "image/png"}],
        "buffers": [{"byteLength": len(blob)}],
        "bufferViews": views,
        "accessors": accs,
    }
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    blob += b"\0" * (-len(blob) % 4)
    total = 12 + 8 + len(js) + 8 + len(blob)
    return (struct.pack("<4sII", b"glTF", 2, total)
            + struct.pack("<I4s", len(js), b"JSON") + js
            + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))


def slug(s):
    s = re.sub(r"[^a-zA-Z0-9]+", "_", s.strip().lower()).strip("_")
    return s or "ruang"


def read_rooms():
    rooms = []
    for raw in ROOMS_FILE.read_text(encoding="utf-8").splitlines():
        raw = raw.strip()
        if not raw or raw.startswith("#"):
            continue
        title, _, sub = raw.partition("|")
        rooms.append((title.strip(), sub.strip()))
    return rooms


def main():
    OUT.mkdir(exist_ok=True)
    rooms = read_rooms()
    if not rooms:
        sys.exit("rooms.txt kosong.")
    previews = []
    for title, sub in rooms:
        tex = make_texture(title, sub)
        buf = io.BytesIO(); tex.save(buf, "PNG")
        name = slug(title)
        (OUT / f"{name}.glb").write_bytes(build_glb(buf.getvalue(), name))
        tex.save(OUT / f"{name}.png")
        previews.append(tex)
        print("OK", f"{name}.glb")
    # lembar preview semua papan
    cols = 2
    tw = 900; th = round(tw * TEX_H / TEX_W)
    rows = (len(previews) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * (tw + 20) + 20, rows * (th + 20) + 20), (60, 60, 60))
    for i, p in enumerate(previews):
        sheet.paste(p.resize((tw, th), Image.LANCZOS), (20 + (i % cols) * (tw + 20), 20 + (i // cols) * (th + 20)))
    sheet.save(OUT / "_preview.png")


if __name__ == "__main__":
    main()

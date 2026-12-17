#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOGO="${1:-$ROOT_DIR/assets/branding/peer_center_logo.png}"

if [[ ! -f "$LOGO" ]]; then
  echo "ERROR: Logo file not found at $LOGO" >&2
  exit 1
fi

RES="$ROOT_DIR/android/app/src/main/res"
IOS_ICON="$ROOT_DIR/ios/Runner/Assets.xcassets/AppIcon.appiconset"
IOS_LAUNCH="$ROOT_DIR/ios/Runner/Assets.xcassets/LaunchImage.imageset"

TMP_CLEAN="$(mktemp -t pcc_clean).png"
# Flood-fill outer white border of the 320x320 icon with #041E3A using stdlib Python (zero deps)
python3 - "$LOGO" "$TMP_CLEAN" <<'PY'
import struct, sys, zlib
from collections import deque

src_path, dst_path = sys.argv[1], sys.argv[2]
with open(src_path, "rb") as f:
    data = f.read()

assert data[:8] == b"\x89PNG\r\n\x1a\n"
pos = 8
ihdr = None
idat = bytearray()
while pos < len(data):
    length = struct.unpack(">I", data[pos:pos+4])[0]
    ctype = data[pos+4:pos+8]
    cdata = data[pos+8:pos+8+length]
    pos += 12 + length
    if ctype == b"IHDR":
        ihdr = cdata
    elif ctype == b"IDAT":
        idat.extend(cdata)
    elif ctype == b"IEND":
        break

w, h, bit_depth, color_type, _, _, _ = struct.unpack(">IIBBBBB", ihdr)
assert bit_depth == 8 and color_type in (2, 6), f"Unsupported PNG mode {bit_depth}/{color_type}"
bpp = 3 if color_type == 2 else 4
raw = zlib.decompress(bytes(idat))
stride = w * bpp

def paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    return a if pa <= pb and pa <= pc else (b if pb <= pc else c)

pixels = bytearray(h * stride)
in_pos = 0
for y in range(h):
    ftype = raw[in_pos]
    in_pos += 1
    row_start = y * stride
    for x in range(stride):
        val = raw[in_pos]
        in_pos += 1
        a = pixels[row_start + x - bpp] if x >= bpp else 0
        b = pixels[row_start - stride + x] if y > 0 else 0
        c = pixels[row_start - stride + x - bpp] if (y > 0 and x >= bpp) else 0
        if ftype == 0:
            recon = val
        elif ftype == 1:
            recon = (val + a) & 0xFF
        elif ftype == 2:
            recon = (val + b) & 0xFF
        elif ftype == 3:
            recon = (val + ((a + b) >> 1)) & 0xFF
        elif ftype == 4:
            recon = (val + paeth(a, b, c)) & 0xFF
        else:
            recon = val
        pixels[row_start + x] = recon

# Flood-fill near-white outer region starting from image edges
bg = (4, 30, 58)
def is_outer_light(idx):
    r, g, b = pixels[idx], pixels[idx + 1], pixels[idx + 2]
    return r > 200 and g > 200 and b > 200

visited = bytearray(w * h)
q = deque()
for x in range(w):
    for y in (0, h - 1):
        p = y * w + x
        if not visited[p] and is_outer_light(p * bpp):
            visited[p] = 1
            q.append((x, y))
for y in range(h):
    for x in (0, w - 1):
        p = y * w + x
        if not visited[p] and is_outer_light(p * bpp):
            visited[p] = 1
            q.append((x, y))

while q:
    cx, cy = q.popleft()
    idx = (cy * w + cx) * bpp
    pixels[idx], pixels[idx + 1], pixels[idx + 2] = bg
    for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
        if 0 <= nx < w and 0 <= ny < h:
            np = ny * w + nx
            if not visited[np] and is_outer_light(np * bpp):
                visited[np] = 1
                q.append((nx, ny))

# Crop 40px off top (where extra padding existed) and pad back to 320x320 centered
out_rows = bytearray()
for y in range(h):
    out_rows.append(0)
    src_y = min(h - 1, y + 18) if y < h - 18 else 0
    if y < 18 or y >= h - 18:
        row = bytes(bg) * w if bpp == 3 else (bytes(bg) + b"\xff") * w
        out_rows.extend(row)
    else:
        out_rows.extend(pixels[src_y * stride:(src_y + 1) * stride])

def chunk(ctype, body):
    return struct.pack(">I", len(body)) + ctype + body + struct.pack(">I", zlib.crc32(ctype + body) & 0xFFFFFFFF)

with open(dst_path, "wb") as f:
    f.write(b"\x89PNG\r\n\x1a\n")
    f.write(chunk(b"IHDR", ihdr))
    f.write(chunk(b"IDAT", zlib.compress(bytes(out_rows), 9)))
    f.write(chunk(b"IEND", b""))
PY

cp "$TMP_CLEAN" "$LOGO"

echo "==> Generating Android launcher icons from $LOGO"
sips -z 48 48 "$TMP_CLEAN" --out "$RES/mipmap-mdpi/ic_launcher.png" >/dev/null
sips -z 72 72 "$TMP_CLEAN" --out "$RES/mipmap-hdpi/ic_launcher.png" >/dev/null
sips -z 96 96 "$TMP_CLEAN" --out "$RES/mipmap-xhdpi/ic_launcher.png" >/dev/null
sips -z 144 144 "$TMP_CLEAN" --out "$RES/mipmap-xxhdpi/ic_launcher.png" >/dev/null
sips -z 192 192 "$TMP_CLEAN" --out "$RES/mipmap-xxxhdpi/ic_launcher.png" >/dev/null

# Adaptive icon foreground (432x432 padded to safe zone 288x288 inside 432x432)
TMP_FG="$(mktemp -t pcc_fg).png"
sips -z 288 288 "$TMP_CLEAN" --out "$TMP_FG" >/dev/null
sips -p 432 432 --padColor 041E3A "$TMP_FG" --out "$RES/drawable/ic_launcher_foreground.png" >/dev/null
rm -f "$TMP_FG"

# Android splash logo
sips -z 220 220 "$TMP_CLEAN" --out "$RES/drawable/launch_logo.png" >/dev/null

echo "==> Generating iOS AppIcon and LaunchImage assets from $LOGO"
if [[ -d "$IOS_ICON" ]]; then
  sips -z 20 20 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-20x20@1x.png" >/dev/null
  sips -z 40 40 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-20x20@2x.png" >/dev/null
  sips -z 60 60 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-20x20@3x.png" >/dev/null
  sips -z 29 29 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-29x29@1x.png" >/dev/null
  sips -z 58 58 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-29x29@2x.png" >/dev/null
  sips -z 87 87 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-29x29@3x.png" >/dev/null
  sips -z 40 40 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-40x40@1x.png" >/dev/null
  sips -z 80 80 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-40x40@2x.png" >/dev/null
  sips -z 120 120 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-40x40@3x.png" >/dev/null
  sips -z 120 120 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-60x60@2x.png" >/dev/null
  sips -z 180 180 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-60x60@3x.png" >/dev/null
  sips -z 76 76 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-76x76@1x.png" >/dev/null
  sips -z 152 152 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-76x76@2x.png" >/dev/null
  sips -z 167 167 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-83.5x83.5@2x.png" >/dev/null
  sips -z 1024 1024 "$TMP_CLEAN" --out "$IOS_ICON/Icon-App-1024x1024@1x.png" >/dev/null
fi

if [[ -d "$IOS_LAUNCH" ]]; then
  sips -z 160 160 "$TMP_CLEAN" --out "$IOS_LAUNCH/LaunchImage.png" >/dev/null
  sips -z 320 320 "$TMP_CLEAN" --out "$IOS_LAUNCH/LaunchImage@2x.png" >/dev/null
  sips -z 480 480 "$TMP_CLEAN" --out "$IOS_LAUNCH/LaunchImage@3x.png" >/dev/null
fi

rm -f "$TMP_CLEAN"
echo "Branding icons & splash assets generated successfully."

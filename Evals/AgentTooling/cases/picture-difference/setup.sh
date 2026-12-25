mkdir -p "$TRIAL/evidence"
/usr/bin/python3 - "$TRIAL/evidence" <<'P'
import struct, sys, zlib


def png(path, button):
    width, height = 402, 874
    rows = []
    for y in range(height):
        row = [(243, 238, 228)] * width
        if y < 96:
            row = [(32, 32, 32)] * width
        if 720 <= y < 770:
            row[60:60 + button] = [(214, 180, 120)] * button
        rows.append(b"\0" + bytes(v for p in row for v in p))
    chunk = lambda kind, body: struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    with open(path, "wb") as out:
        out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                  + chunk(b"IDAT", zlib.compress(b"".join(rows))) + chunk(b"IEND", b""))


png(sys.argv[1] + "/before.png", 220)
png(sys.argv[1] + "/after.png", 282)
P

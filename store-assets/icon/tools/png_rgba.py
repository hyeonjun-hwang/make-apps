#!/usr/bin/env python3
"""8비트 RGB PNG를 32비트 RGBA PNG(알파 전부 255)로 바꾼다. 표준 라이브러리만 사용.

Google Play 아이콘 규격이 '32-bit PNG'라서 필요하다. Chrome은 완전 불투명한 화면을
저장할 때 알파 채널을 빼 버리므로, 내보낸 뒤 이 스크립트로 알파 채널을 다시 붙인다.
사용법: python3 png_rgba.py <in.png> <out.png>
"""
import struct
import sys
import zlib

SIG = b"\x89PNG\r\n\x1a\n"


def chunks(data):
    pos = len(SIG)
    while pos < len(data):
        (length,) = struct.unpack(">I", data[pos : pos + 4])
        ctype = data[pos + 4 : pos + 8]
        yield ctype, data[pos + 8 : pos + 8 + length]
        pos += 12 + length


def paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c


def unfilter(raw, width, height, bpp):
    stride = width * bpp
    rows, prev, pos = [], bytearray(stride), 0
    for _ in range(height):
        ftype, line = raw[pos], bytearray(raw[pos + 1 : pos + 1 + stride])
        pos += 1 + stride
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if ftype == 1:
                line[i] = (line[i] + a) & 0xFF
            elif ftype == 2:
                line[i] = (line[i] + b) & 0xFF
            elif ftype == 3:
                line[i] = (line[i] + ((a + b) >> 1)) & 0xFF
            elif ftype == 4:
                line[i] = (line[i] + paeth(a, b, c)) & 0xFF
        rows.append(line)
        prev = line
    return rows


def chunk(ctype, body):
    return struct.pack(">I", len(body)) + ctype + body + struct.pack(">I", zlib.crc32(ctype + body) & 0xFFFFFFFF)


def main(src, dst):
    data = open(src, "rb").read()
    assert data.startswith(SIG), "PNG 파일이 아닙니다"
    idat, ihdr, keep = b"", None, []
    for ctype, body in chunks(data):
        if ctype == b"IHDR":
            ihdr = body
        elif ctype == b"IDAT":
            idat += body
        elif ctype in (b"sRGB", b"gAMA", b"cHRM", b"iCCP", b"pHYs"):
            keep.append((ctype, body))
    width, height, depth, color, _, _, interlace = struct.unpack(">IIBBBBB", ihdr)
    if color == 6:
        open(dst, "wb").write(data)  # 이미 RGBA
        return
    assert depth == 8 and color == 2 and interlace == 0, f"지원하지 않는 형식 (depth={depth}, color={color})"
    rows = unfilter(zlib.decompress(idat), width, height, 3)
    out = bytearray()
    for line in rows:
        out.append(0)
        rgba = bytearray(width * 4)
        rgba[0::4], rgba[1::4], rgba[2::4] = line[0::3], line[1::3], line[2::3]
        rgba[3::4] = b"\xff" * width
        out += rgba
    png = SIG + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    for ctype, body in keep:
        png += chunk(ctype, body)
    png += chunk(b"IDAT", zlib.compress(bytes(out), 9)) + chunk(b"IEND", b"")
    open(dst, "wb").write(png)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])

"""Builds osd-font.bin: the glyphs the camera chip uses to draw the date and time on the video.
Layout measured on the device: up to 32 glyphs of 16x32 pixels, 1 bit per pixel, 2 bytes per row (64 bytes each),
in the order of the template string. Drawn with Pillow's bundled default font (SIL Open Font License).
Usage: python tools/osd-font.py <output.bin> [lsb|msb]"""
import sys
from PIL import Image, ImageDraw, ImageFont

TEMPLATE = " 0123456789:/."   # the order the chip expects for the timestamp
W, H = 16, 32

def glyph(ch, font):
    img = Image.new("1", (W, H), 0)
    d = ImageDraw.Draw(img)
    l, t, r, b = d.textbbox((0, 0), ch, font=font, stroke_width=1)
    d.text(((W - (r - l)) // 2 - l, (H - (b - t)) // 2 - t), ch, fill=1, font=font, stroke_width=1, stroke_fill=1)   # bold: thin strokes vanish on video
    return img

def pack(img, msb):
    out = bytearray()
    for y in range(H):
        for half in (0, 8):
            v = 0
            for i in range(8):
                if img.getpixel((half + i, y)):
                    v |= (0x80 >> i) if msb else (1 << i)
            out.append(v)
    return bytes(out)

if __name__ == "__main__":
    msb = (sys.argv[2] if len(sys.argv) > 2 else "lsb") == "msb"  # the chip reads the leftmost pixel from bit 0
    font = ImageFont.load_default(size=24)   # room for the bold stroke in 16 px
    data = b"".join(pack(glyph(c, font), msb) for c in TEMPLATE)
    data += bytes(2048 - len(data))
    assert len(data) == 2048
    open(sys.argv[1], "wb").write(data)
    # self-check: the "1" glyph has ink and the space is empty
    i1 = TEMPLATE.index("1") * 64
    assert any(data[i1:i1 + 64]) and not any(data[:64])

#!/usr/bin/env python3
"""Join GIFs of the same size into one, each part keeping its own palette.

ffmpeg's GIF encoder only diff-encodes frames against the global palette, so one GIF built
from several palettes loses its frame-to-frame transparency and grows by half. Encoding each
part on its own and splicing them here keeps both: every frame of a later part gets that part's
global colour table as a local one; its LZW data is copied byte for byte.

usage: gif_concat.py out.gif part1.gif part2.gif ...
"""
import sys


def blocks(data):
    """Yields (kind, bytes) for each top-level block after the header, LSD and global table."""
    flags = data[10]
    pos = 13 + (3 * 2 ** ((flags & 7) + 1) if flags & 0x80 else 0)
    while pos < len(data):
        start = pos
        tag = data[pos]
        if tag == 0x3B:
            return
        if tag == 0x21:
            label = data[pos + 1]
            pos += 2
            while data[pos]:
                pos += data[pos] + 1
            pos += 1
            yield ("ext%02x" % label, data[start:pos])
        elif tag == 0x2C:
            local = data[pos + 9]
            pos += 10
            if local & 0x80:
                pos += 3 * 2 ** ((local & 7) + 1)
            pos += 1  # LZW minimum code size
            while data[pos]:
                pos += data[pos] + 1
            pos += 1
            yield ("image", data[start:pos])
        else:
            raise ValueError("unexpected GIF block 0x%02x at %d" % (tag, pos))


def global_table(data):
    flags = data[10]
    if not flags & 0x80:
        raise ValueError("part has no global colour table")
    return flags & 7, data[13:13 + 3 * 2 ** ((flags & 7) + 1)]


def main():
    out_path, parts = sys.argv[1], sys.argv[2:]
    datas = [open(path, "rb").read() for path in parts]
    first = datas[0]
    if any(d[6:10] != first[6:10] for d in datas):
        raise SystemExit("parts differ in size")
    table_end = 13 + len(global_table(first)[1])
    out = bytearray(first[:table_end])
    for index, data in enumerate(datas):
        size_bits, table = global_table(data)
        for kind, block in blocks(data):
            if kind == "extff" and index > 0:
                continue  # the loop extension comes from the first part only
            if kind == "image" and index > 0:
                if block[9] & 0x80:
                    out += block  # already carries its own table
                    continue
                descriptor = bytearray(block[:10])
                descriptor[9] = (descriptor[9] & 0x40) | 0x80 | size_bits
                out += descriptor + table + block[10:]
                continue
            out += block
    out.append(0x3B)
    open(out_path, "wb").write(out)


if __name__ == "__main__":
    main()

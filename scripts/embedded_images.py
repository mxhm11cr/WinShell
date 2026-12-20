#!/usr/bin/env python3
"""Carve embedded PNG and SVG images out of a binary (e.g. XAML shell DLLs).
usage: embedded_images.py <file> <out_dir>"""
import os, re, sys
src, out = sys.argv[1], sys.argv[2]
d = open(src, "rb").read()
os.makedirs(out, exist_ok=True)
n = 0
for m in re.finditer(rb"\x89PNG\r\n\x1a\n", d):
    end = d.find(b"IEND", m.start())
    if end < 0: continue
    blob = d[m.start():end + 8]
    open(os.path.join(out, "png_%06x.png" % m.start()), "wb").write(blob); n += 1
for m in re.finditer(rb"<svg[\s>]", d):
    end = d.find(b"</svg>", m.start())
    if 0 < end - m.start() < 200000:
        open(os.path.join(out, "svg_%06x.svg" % m.start()), "wb").write(d[m.start():end + 6]); n += 1
print("%s: %d images" % (os.path.basename(src), n))

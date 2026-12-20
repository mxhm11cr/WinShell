#!/usr/bin/env python3
"""Extract icon groups from a Windows PE / MUN resource file into multi-size .ico files.

usage: peicons.py <file.dll|.exe|.mun> <out_dir>
Writes <out_dir>/<group id or name>.ico for every RT_GROUP_ICON, rebuilt from RT_ICON
entries (PNG and BMP frames kept byte-exact). Pure stdlib; no Windows needed.
"""
import os
import struct
import sys

RT_ICON, RT_GROUP_ICON = 3, 14


class PE:
    def __init__(self, data):
        self.d = data
        if data[:2] != b"MZ":
            raise ValueError("not a PE file")
        pe = struct.unpack_from("<I", data, 0x3C)[0]
        if data[pe:pe + 4] != b"PE\0\0":
            raise ValueError("bad PE signature")
        nsec, = struct.unpack_from("<H", data, pe + 6)
        optsize, = struct.unpack_from("<H", data, pe + 20)
        opt = pe + 24
        magic, = struct.unpack_from("<H", data, opt)
        ddir = opt + (96 if magic == 0x10B else 112)
        self.rsrc_rva, self.rsrc_size = struct.unpack_from("<II", data, ddir + 2 * 8)
        self.sections = []
        so = opt + optsize
        for i in range(nsec):
            vsize, va, rsize, rptr = struct.unpack_from("<IIII", data, so + i * 40 + 8)
            self.sections.append((va, max(vsize, rsize), rptr))

    def off(self, rva):
        for va, size, rptr in self.sections:
            if va <= rva < va + size:
                return rva - va + rptr
        raise ValueError("rva %x not mapped" % rva)

    def _dir(self, o):
        base = self.off(self.rsrc_rva)
        named, ids = struct.unpack_from("<HH", self.d, base + o + 12)
        out = []
        for i in range(named + ids):
            name, target = struct.unpack_from("<II", self.d, base + o + 16 + i * 8)
            if name & 0x80000000:
                so = base + (name & 0x7FFFFFFF)
                ln, = struct.unpack_from("<H", self.d, so)
                key = self.d[so + 2:so + 2 + ln * 2].decode("utf-16-le")
            else:
                key = name
            out.append((key, target))
        return out

    def resources(self, rtype):
        """{id: bytes} for the first language of each resource of type rtype."""
        if not self.rsrc_rva:
            return {}
        base = self.off(self.rsrc_rva)
        res = {}
        for t, tgt in self._dir(0):
            if t != rtype or not tgt & 0x80000000:
                continue
            for rid, ntgt in self._dir(tgt & 0x7FFFFFFF):
                langs = self._dir(ntgt & 0x7FFFFFFF) if ntgt & 0x80000000 else [(0, ntgt)]
                if not langs:
                    continue
                entry = base + (langs[0][1] & 0x7FFFFFFF)
                rva, size = struct.unpack_from("<II", self.d, entry)
                o = self.off(rva)
                res[rid] = self.d[o:o + size]
        return res


def build_ico(group, icons):
    _, typ, count = struct.unpack_from("<HHH", group, 0)
    entries, blobs = [], []
    for i in range(count):
        w, h, cc, r, planes, bpp, size, nid = struct.unpack_from("<BBBBHHIH", group, 6 + i * 14)
        blob = icons.get(nid)
        if blob is None:
            continue
        entries.append((w, h, cc, r, planes, bpp, len(blob)))
        blobs.append(blob)
    if not blobs:
        return None
    out = bytearray(struct.pack("<HHH", 0, 1, len(blobs)))
    offset = 6 + 16 * len(blobs)
    for (w, h, cc, r, planes, bpp, size), blob in zip(entries, blobs):
        out += struct.pack("<BBBBHHII", w, h, cc, r, planes, bpp, size, offset)
        offset += size
    for b in blobs:
        out += b
    return bytes(out)


def main():
    src, dst = sys.argv[1], sys.argv[2]
    with open(src, "rb") as f:
        pe = PE(f.read())
    icons = pe.resources(RT_ICON)
    groups = pe.resources(RT_GROUP_ICON)
    os.makedirs(dst, exist_ok=True)
    n = 0
    for gid, g in groups.items():
        ico = build_ico(g, icons)
        if ico:
            with open(os.path.join(dst, "%s.ico" % gid), "wb") as f:
                f.write(ico)
            n += 1
    print("%s: %d icon groups" % (os.path.basename(src), n))


if __name__ == "__main__":
    main()

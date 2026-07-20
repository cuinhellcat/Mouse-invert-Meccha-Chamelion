#!/usr/bin/env python3
"""Invert the mouse Y axis in MECCHA CHAMELEON (Unreal Engine 5.6).

Finds the InputModifierNegate export that is attached to the mouse look
action and switches its bY from the default (true) to false.

Usage: patch_imc.py <path/to/IMC_Default_FirstPerson>   (without extension)
"""
import struct
import sys

# Unversioned property block of the modifier we are looking for.
#   bX=false, bY=true (default), bZ=false  -> Y axis gets mirrored
ORIGINAL = bytes.fromhex("8002810303")
#   bX=false, bY=false, bZ=true (default)  -> Y axis is NOT mirrored
PATCHED = bytes.fromhex("8002800303")


def parse_summary(ua):
    """Return (name_count, name_offset, export_count, export_offset).

    The package summary has a variable-length custom version array, so we
    anchor on the package path string instead of walking it field by field.
    """
    i = ua.find(b"/Game/", 0, 2048)
    if i < 0:
        raise SystemExit("  ERROR: package path not found - unexpected format.")
    slen = struct.unpack_from("<i", ua, i - 4)[0]
    flags_off = i + slen  # PackageFlags sit right behind the string
    nc, no = struct.unpack_from("<ii", ua, flags_off + 4)
    ec, eo = struct.unpack_from("<ii", ua, flags_off + 28)
    return nc, no, ec, eo


def read_names(ua, offset, count):
    p = offset
    names = []
    for _ in range(count):
        n = struct.unpack_from("<i", ua, p)[0]
        p += 4
        names.append(ua[p:p + n].decode("utf-8", "replace").rstrip("\0"))
        p += n + 4  # two 16-bit hashes
    return names


def parse_exports(ua, names, ec, eo, hdr):
    """Export entry size depends on the engine version, so try the plausible
    strides and keep the one where every entry parses consistently."""
    for stride in (96, 100, 104, 92, 108, 88, 112):
        out, ok = [], True
        for i in range(ec):
            q = eo + i * stride
            if q + 44 > len(ua):
                ok = False
                break
            idx, num = struct.unpack_from("<II", ua, q + 16)
            ssize, soff = struct.unpack_from("<qq", ua, q + 28)
            if idx >= len(names) or ssize <= 0 or soff < hdr:
                ok = False
                break
            nm = names[idx] if num == 0 else f"{names[idx]}_{num - 1}"
            out.append((nm, ssize, soff - hdr))
        if ok and len(out) == ec:
            return out, stride
    raise SystemExit("  ERROR: cannot read export map - different game version?")


def main(base):
    ua = open(base + ".uasset", "rb").read()
    ux = bytearray(open(base + ".uexp", "rb").read())
    nc, no, ec, eo = parse_summary(ua)
    hdr = len(ua)
    names = read_names(ua, no, nc)
    exports, stride = parse_exports(ua, names, ec, eo, hdr)
    print(f"  {len(names)} names, {len(exports)} exports (stride {stride})")

    hits, already = [], []
    for nm, ssize, rel in exports:
        if "InputModifierNegate" not in nm:
            continue
        blob = bytes(ux[rel:rel + ssize])
        if blob.startswith(ORIGINAL):
            hits.append((nm, rel))
        elif blob.startswith(PATCHED):
            already.append(nm)

    if already and not hits:
        print(f"  Already patched ({', '.join(already)}) - nothing to do.")
        return 0
    if len(hits) != 1:
        print(f"  ERROR: found {len(hits)} matching modifiers, expected exactly 1.")
        print("  The game was probably updated and the asset changed.")
        return 1

    nm, rel = hits[0]
    ux[rel:rel + len(PATCHED)] = PATCHED
    open(base + ".uexp", "wb").write(bytes(ux))
    print(f"  {nm}: bY set to false (Y axis inverted)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))

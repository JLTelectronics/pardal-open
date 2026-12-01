#!/usr/bin/env python3
import struct, sys, base64
from xml.sax.saxutils import quoteattr, escape

def decode(b):
    assert b[:4] == b"ABX\0", b[:4]
    p = 4; tab = []; out = []; depth = 0; open_tag = False
    def u16():
        nonlocal p; v = struct.unpack(">H", b[p:p+2])[0]; p += 2; return v
    def s():
        nonlocal p; n = u16(); v = b[p:p+n].decode("utf-8", "replace"); p += n; return v
    def interned():
        i = u16()
        if i == 0xFFFF:
            v = s(); tab.append(v); return v
        return tab[i]
    def value(t):
        nonlocal p
        if t == 1: return None
        if t == 2: return s()
        if t == 3: return interned()
        if t in (4, 5):
            n = u16(); v = b[p:p+n]; p += n
            return v.hex() if t == 4 else base64.b64encode(v).decode()
        if t in (6, 7):
            v = struct.unpack(">i", b[p:p+4])[0]; p += 4; return hex(v & 0xffffffff)[2:] if t == 7 else str(v)
        if t in (8, 9):
            v = struct.unpack(">q", b[p:p+8])[0]; p += 8; return hex(v & (2**64-1))[2:] if t == 9 else str(v)
        if t == 10: v = struct.unpack(">f", b[p:p+4])[0]; p += 4; return repr(v)
        if t == 11: v = struct.unpack(">d", b[p:p+8])[0]; p += 8; return repr(v)
        if t == 12: return "true"
        if t == 13: return "false"
        raise ValueError(f"type {t} @ {p}")
    try:
        while p < len(b):
            tok = b[p]; p += 1; ev = tok & 0xF; t = tok >> 4
            if ev == 15:
                n = interned(); v = value(t); out.append(f" {n}={quoteattr(v or '')}"); continue
            if open_tag: out.append(">"); open_tag = False
            if ev == 0: continue
            if ev == 1: break
            if ev == 2:
                out.append("\n" + "  " * depth + "<" + interned()); depth += 1; open_tag = True
            elif ev == 3:
                depth -= 1; out.append("</" + interned() + ">")
            elif ev in (4, 5, 7, 9, 10):
                v = value(t); out.append(escape(v or ""))
            else:
                value(t)
    except Exception as e:
        out.append(f"\n<!-- DECODEERFOUT @ {p}/{len(b)}: {e!r} -->")
    return "".join(out)

if __name__ == "__main__":
    sys.stdout.write(decode(open(sys.argv[1], "rb").read()) + "\n")

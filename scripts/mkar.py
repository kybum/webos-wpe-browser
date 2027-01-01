#!/usr/bin/env python3
"""Empacota .ipk webOS (arquivos: debian-binary, control.tar.gz, data.tar.gz).

Formato "ar" (sysv): cabeçalho de 60 bytes por membro, alinhamento a 2.
Uso: mkar.py --out arquivo.ipk <dir-pai-com-membros>
       (procura debian-binary, control.tar.gz, data.tar.gz nesse diretório)
"""
import sys, os

def ar_member(name: bytes, data: bytes) -> bytes:
    # sysv: name(16) mtime(12) uid(6) gid(6) mode(8) size(10) "`\n"(2) = 60
    hdr = (name.ljust(16) + b"0".ljust(12) + b"0".ljust(6) + b"0".ljust(6)
           + b"100644".ljust(8) + f"{len(data)}".encode().ljust(10) + b"`\n")
    assert len(hdr) == 60, len(hdr)
    pad = b"\n" if len(data) % 2 else b""
    return hdr + data + pad

def main():
    args = sys.argv[1:]
    out = None
    if args and args[0] == "--out":
        out, args = args[1], args[2:]
    if not out or not args:
        sys.exit(__doc__)
    base = args[0] if os.path.isdir(args[0]) else os.path.dirname(args[0]) or "."
    names = ["debian-binary", "control.tar.gz", "data.tar.gz"]
    blob = b"!<arch>\n"
    for n in names:
        p = os.path.join(base, n)
        if not os.path.isfile(p):
            sys.exit(f"faltando membro do ipk: {p}")
        blob += ar_member(n.encode(), open(p, "rb").read())
    open(out, "wb").write(blob)
    print(f"{out}: {len(blob)/1e6:.1f} MB")

if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Resources/icon-1024.png'den Windows simgesi üretir: windows/HowsGoin/Assets/HowsGoin.ico (+ logo-256.png).
macOS'taki `sips` ile yeniden boyutlandırır; ICO girdileri PNG olarak paketlenir (Windows Vista+)."""
import os, struct, subprocess, sys, tempfile

src = sys.argv[1] if len(sys.argv) > 1 else "Resources/icon-1024.png"
out_dir = sys.argv[2] if len(sys.argv) > 2 else "windows/HowsGoin/Assets"
sizes = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
tmp = tempfile.mkdtemp()
pngs = []
for s in sizes:
    p = os.path.join(tmp, f"{s}.png")
    subprocess.run(["sips", "-z", str(s), str(s), src, "--out", p], check=True, capture_output=True)
    pngs.append(open(p, "rb").read())
header = struct.pack("<HHH", 0, 1, len(sizes))
offset = 6 + 16 * len(sizes)
entries, data = b"", b""
for s, png in zip(sizes, pngs):
    entries += struct.pack("<BBBBHHII", s % 256, s % 256, 0, 0, 1, 32, len(png), offset + len(data))
    data += png
os.makedirs(out_dir, exist_ok=True)
open(os.path.join(out_dir, "HowsGoin.ico"), "wb").write(header + entries + data)
subprocess.run(["sips", "-z", "256", "256", src, "--out", os.path.join(out_dir, "logo-256.png")], check=True, capture_output=True)
print(f"✓ {out_dir}/HowsGoin.ico ({len(sizes)} boyut)")

"""Losslessly inspect the local TAP; optionally use the project-local SkoolKit.

Original bytes stay under analysis/generated and are excluded from release builds.
"""
from pathlib import Path
import hashlib
import json
import os
import struct
import subprocess
import sys
import zlib

ROOT = Path(__file__).resolve().parents[1]


def read_blocks(data):
    blocks = []
    offset = 0
    while offset < len(data):
        if offset + 2 > len(data):
            raise ValueError(f"Truncated block length at {offset}")
        length = struct.unpack_from("<H", data, offset)[0]
        block = data[offset + 2:offset + 2 + length]
        if length < 2 or len(block) != length:
            raise ValueError(f"Invalid block at {offset}")
        checksum = 0
        for value in block:
            checksum ^= value
        if checksum:
            raise ValueError(f"Checksum failed at {offset}")
        info = {"number": len(blocks) + 1, "offset": offset,
                "length": length, "flag": block[0], "checksum_valid": True}
        if block[0] == 0 and length == 19:
            kind, name, size, param1, param2 = struct.unpack("<B10sHHH", block[1:-1])
            info.update(type=kind, name=name.decode("ascii").rstrip(),
                        data_length=size, parameter1=param1, parameter2=param2)
        blocks.append((info, block[1:-1]))
        offset += 2 + length
    return blocks


def spectrum_png(screen):
    """Decode the Spectrum's interleaved bitmap and 8x8 colour attributes."""
    rows = bytearray()
    for y in range(192):
        rows.append(0)
        row = ((y & 0xC0) << 5) | ((y & 7) << 8) | ((y & 0x38) << 2)
        for x in range(256):
            attr = screen[6144 + (y // 8) * 32 + x // 8]
            ink = attr & 7
            paper = (attr >> 3) & 7
            color = ink if screen[row + x // 8] & (0x80 >> (x % 8)) else paper
            intensity = 255 if attr & 64 else 205
            rows.extend((intensity if color & 2 else 0,
                         intensity if color & 4 else 0,
                         intensity if color & 1 else 0))
    def chunk(kind, value):
        return struct.pack(">I", len(value)) + kind + value + struct.pack(">I", zlib.crc32(kind + value))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 256, 192, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def main():
    output = ROOT / "analysis/generated"
    output.mkdir(parents=True, exist_ok=True)
    data = (ROOT / "PENETRAT.TAP").read_bytes()
    blocks = read_blocks(data)
    report = {"file": "PENETRAT.TAP", "sha256": hashlib.sha256(data).hexdigest(),
              "size": len(data), "blocks": [info for info, _ in blocks]}
    (output / "tape.json").write_text(json.dumps(report, indent=2) + "\n")
    for index, (info, payload) in enumerate(blocks):
        if info.get("type") == 3:
            following = blocks[index + 1][1]
            if len(following) != info["data_length"]:
                raise ValueError("Header/data size mismatch")
            (output / (info["name"] + ".bin")).write_bytes(following)
            if info["data_length"] == 6912:
                (output / "loading-screen.png").write_bytes(spectrum_png(following))
    skoolkit = ROOT / ".tools/python"
    if (skoolkit / "skoolkit").exists():
        env = dict(os.environ, PYTHONPATH=str(skoolkit))
        commands = [
            ("loader.txt", ["tapinfo.py", "-b", "2", str(ROOT / "PENETRAT.TAP")]),
            ("raw-disassembly.skool", ["sna2skool.py", "-H", "-o", "32768", str(output / "p.bin")]),
        ]
        for name, args in commands:
            result = subprocess.run([sys.executable, str(skoolkit / "bin" / args[0]), *args[1:]],
                                    env=env, capture_output=True, text=True, check=True)
            (output / name).write_text(result.stdout, encoding="utf-8")
        subprocess.run([sys.executable, str(skoolkit / "bin/tap2sna.py"),
                        "--start", "32768", "PENETRAT.TAP", str(output / "loaded.z80")],
                       env=env, cwd=ROOT, check=True)
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()

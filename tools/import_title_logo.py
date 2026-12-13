"""Decode the original title pen's RLE drawing stream ($8251, table $EBBF).

Emits ordered rectangles, not executable Z80 code or a screenshot. Low command
bits choose two-pixel ink pairs; high bits select eight movement directions.
"""
import json
from pathlib import Path
from analyze_tape import read_blocks

ROOT = Path(__file__).resolve().parents[1]


def decode_logo(payload):
    def byte(address):
        return payload[address - 0x8000]
    pointer = 0xEBBF
    stamps = []
    paths = []
    operations = 0
    directions = [(0, -1), (1, -1), (1, 0), (1, 1),
                  (0, 1), (-1, 1), (-1, 0), (-1, -1)]
    while True:
        pointer += 1
        address = byte(pointer) + 256 * byte(pointer + 1)
        nibble = byte(pointer + 2)
        pointer += 3
        if nibble == 0:
            break
        x = (address & 31) * 8 + (4 if nibble == 2 else 0)
        y = ((address >> 8) & 7) + ((address >> 2) & 0x38) + ((address >> 5) & 0xC0)
        path = []
        while byte(pointer):
            count = 1
            repetitions = 1
            command = byte(pointer)
            if command & 128:
                repetitions = command & 31
                count = ((command >> 5) & 3) + 1
                pointer += 1
            sequence = [byte(pointer + i) for i in range(count)]
            pointer += count
            for _ in range(repetitions):
                for command in sequence:
                    ink = command & 3
                    if ink:
                        stamps.append([x + (2 if ink == 2 else 0), y, 4 if ink == 3 else 2, 4])
                        path.append([x + (3 if ink == 2 else 1 if ink == 1 else 2), y + 2])
                    elif path:
                        paths.append(path)
                        path = []
                    dx, dy = directions[(command >> 4) & 7]
                    x += dx * 4
                    y += dy * 4
                    operations += 1
                    if operations > 10000:
                        raise ValueError("Unterminated title stream")
        if path:
            paths.append(path)
    min_x = min(s[0] for s in stamps)
    min_y = min(s[1] for s in stamps)
    width = max(s[0] + s[2] for s in stamps) - min_x
    height = max(s[1] + s[3] for s in stamps) - min_y
    return {"source": "PENETRAT.TAP title drawing stream at $EBBF; decoder at $8251",
            "source_origin": [min_x, min_y],
            "width": width, "height": height,
            "paths": [[[x - min_x, y - min_y] for x, y in path] for path in paths],
            "stamps": [[x - min_x, y - min_y, w, h] for x, y, w, h in stamps]}


def main():
    blocks = read_blocks((ROOT / "PENETRAT.TAP").read_bytes())
    logo = decode_logo(blocks[5][1])
    (ROOT / "data/title_logo.json").write_text(json.dumps(logo, separators=(",", ":")) + "\n")
    print(f"Original title: {len(logo['stamps'])} ink stamps, {logo['width']} x {logo['height']}")


if __name__ == "__main__":
    main()

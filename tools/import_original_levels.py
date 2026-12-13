"""Import Penetrator's three-byte terrain records from the supplied TAP.

The renderer at $9E57/$9854 advances IY by three per four-pixel column.
$98FC masks flag bits 0-1; bit 1 selects the missile sprite at $C4D2,
otherwise the radar at $C78E (and increments radar strength at $B7D2).
$89C2 tests bit 6 for stage boundaries. $89FC tests bit 7 for turn markers.
"""
import json
from pathlib import Path
from analyze_tape import read_blocks

ROOT = Path(__file__).resolve().parents[1]
STARTS = [0xD000, 0xD630, 0xDC30, 0xE230, 0xE830]
COLUMN_WIDTH = 10  # Four Spectrum pixels, enlarged 2.5x horizontally.


def decode_stage(payload, address, depot=False):
    records = []
    for index in range(600):
        offset = address - 0x8000 + index * 3
        flags, floor, ceiling = payload[offset:offset + 3]
        if not 8 <= ceiling < floor <= 179:
            raise ValueError(f"Invalid corridor at {address + index * 3:04X}")
        records.append((flags, floor, ceiling))
        if (depot and flags & 128) or (not depot and flags & 64):
            return records
    raise ValueError(f"No terminator at {address:04X}")


def screen_y(value):
    # Map original playable scanlines 8..179 to logical scanlines 52..326.
    return round(52 + (value - 8) * 274 / 171, 3)


def main():
    blocks = read_blocks((ROOT / "PENETRAT.TAP").read_bytes())
    payload = blocks[5][1]
    path = ROOT / "data/stages.json"
    data = json.loads(path.read_text())
    data["note"] = "Terrain and ground-defense placements decoded from the supplied PENETRAT.TAP. Rendering scale, flight tuning and drone waves are remake adaptations."
    data["source_sha256"] = "debc9a5084558ae014dc830ab3b14d5b0d39a94fe9cb47255c79cfc600ee7b23"
    for index, address in enumerate(STARTS):
        records = decode_stage(payload, address, depot=index == 4)
        stage = data["stages"][index]
        stage["source_address"] = f"${address:04X}"
        stage["column_width"] = COLUMN_WIDTH
        stage["length"] = (len(records) - 1) * COLUMN_WIDTH
        stage["floor"] = [screen_y(record[1]) for record in records]
        stage["ceiling"] = [screen_y(record[2]) for record in records]
        stage["radars"] = [i * COLUMN_WIDTH for i, record in enumerate(records) if record[0] & 3 == 1]
        stage["missiles"] = [i * COLUMN_WIDTH for i, record in enumerate(records) if record[0] & 3 == 2]
        # The depot replaces the last adjacent radar pair with its special store.
        if index == 4:
            stage["core_x"] = sum(stage["radars"][-2:]) / 2
            stage["radars"] = stage["radars"][:-2]
            stage["drones"] = []
        else:
            # Additional authored waves provide more simultaneous airborne targets.
            stage["drones"] = [x + stagger for x in range(1000, int(stage["length"]) - 450, 640)
                               for stagger in ([0, 105] if index < 2 else [0, 90, 180])]
        print(f"Stage {index + 1}: {len(records)} columns, {len(stage['radars'])} radar, {len(stage['missiles'])} missiles, {len(stage['drones'])} drones")
    path.write_text(json.dumps(data, indent=2) + "\n")


if __name__ == "__main__":
    main()

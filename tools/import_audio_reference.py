"""Read original beeper phrase parameters; pitches are loop-timing estimates."""
import json
import math
from pathlib import Path
from analyze_tape import read_blocks

ROOT = Path(__file__).resolve().parents[1]


def phrase(payload, address):
    notes = []
    for index in range(128):
        offset = address - 0x8000 + index * 4
        high, low, delta, repeats = payload[offset:offset + 4]
        if high == 0:
            return notes
        hz = 3500000 / (((high & 127) + low) * 154 + 100)
        notes.append({"high_delay": high & 127, "low_delay": low,
                      "silent": bool(high & 128), "sweep": delta if delta < 128 else delta - 256,
                      "repeats": repeats, "estimated_hz": round(hz, 3),
                      "midi": round(69 + 12 * math.log2(hz / 440))})
    raise ValueError("Unterminated phrase")


def main():
    payload = read_blocks((ROOT / "PENETRAT.TAP").read_bytes())[5][1]
    phrases = {name: phrase(payload, address) for name, address in
               [("phrase_ecd0", 0xECD0), ("stage_ed1d", 0xED1D), ("phrase_edce", 0xEDCE)]}
    reference = {"source": "Penetrator beeper routine $A385 and phrase tables $ECD0/$ED1D/$EDCE",
                 "note": "Estimated pitches; the remake uses a new rhythm, harmony and synthesis.",
                 "stage_motif": [n["midi"] for n in phrases["stage_ed1d"] if not n["silent"]],
                 "rise_motif": [n["midi"] for n in phrases["phrase_edce"][:14]],
                 "phrases": phrases}
    (ROOT / "data/audio_reference.json").write_text(json.dumps(reference, indent=2) + "\n")
    print("Decoded original phrase lengths:", {key: len(value) for key, value in phrases.items()})


if __name__ == "__main__":
    main()

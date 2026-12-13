"""Inspect synthesized PCM and assemble a convenient effect audition WAV."""
from array import array
import hashlib
import math
from pathlib import Path
import wave

ROOT = Path(__file__).resolve().parents[1] / "build/audio"
ORDER = ["shot", "bomb", "blast", "hurt", "checkpoint", "firework_launch", "firework_pop"]
samples = {}
hashes = set()
for name in [*ORDER, "music"]:
    with wave.open(str(ROOT / (name + ".wav"))) as stream:
        assert stream.getnchannels() == 1 and stream.getsampwidth() == 2
        assert stream.getframerate() == 22050
        raw = stream.readframes(stream.getnframes())
    pcm = array("h", raw)
    peak = max(abs(value) for value in pcm)
    rms = math.sqrt(sum(value * value for value in pcm) / len(pcm))
    assert 50 < rms and peak < 30000, (name, peak, rms)
    assert abs(pcm[0]) < 10 and abs(pcm[-1]) < 100, (name, "edge click")
    digest = hashlib.sha256(raw).hexdigest()
    assert digest not in hashes, (name, "duplicated sound")
    hashes.add(digest)
    samples[name] = pcm
    print(f"PASS {name}: {len(pcm)/22050:.3f}s, peak {peak}, RMS {rms:.0f}")
assert len(samples["music"]) == 16 * 22050
assert abs(samples["music"][-1] - samples["music"][0]) < 100
showcase = array("h", [0] * 6615)
for name in ORDER:
    showcase.extend(samples[name])
    showcase.extend([0] * 11025)
with wave.open(str(ROOT / "effects-showcase.wav"), "wb") as stream:
    stream.setparams((1, 2, 22050, 0, "NONE", "not compressed"))
    stream.writeframes(showcase.tobytes())
print("PASS music loop boundary and duration; wrote effects-showcase.wav")

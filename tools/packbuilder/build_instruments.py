"""Builds the instrument sample sets the app uses to play bird calls on real instruments.

Source: VSCO 2 Community Edition (CC0), https://github.com/sgossner/VSCO-2-CE
Each sample is decoded once, mixed to mono, resampled to 48 kHz with soxr VHQ, its true
pitch measured with pYIN (so tuning is exact, whatever the file name says), trimmed to
the attack, cut to at most 3.5 s with a gentle fade, and written as 24-bit WAV.

Output: app/assets/instruments/<id>/<n>.wav and app/assets/instruments/index.json
Usage: .venv/bin/python tools/packbuilder/build_instruments.py
"""
from __future__ import annotations

import io
import json
import re
import sys
import urllib.parse
from pathlib import Path

import numpy as np
import soundfile as sf
import soxr

sys.path.insert(0, str(Path(__file__).parent))
from build_packs import CACHE, ROOT, SR, get_bytes, get_json, log  # noqa: E402

OUT = ROOT / "app" / "assets" / "instruments"
RAW = "https://raw.githubusercontent.com/sgossner/VSCO-2-CE/master/"
MAX_SEC = 3.5

# id, label, folder, file filter, playable range (MIDI), sustained?, unpitched?
INSTRUMENTS = [
    ("violin", "Violin", "Strings/Solo Violin/Arco Vib", r"_f\.wav$", (55, 100), True),
    ("strings", "Strings", "Strings/Violin Section/susVib", r"_v2\.wav$", (55, 96), True),
    ("cello", "Cello", "Strings/Cello Section/susvib", r"_v3_1\.wav$", (36, 81), True),
    ("flute", "Flute", "Woodwinds/Flute/susvib", r"_v1_1\.wav$", (60, 96), True),
    ("clarinet", "Clarinet", "Woodwinds/Clarinet/susLong", r"_v2_rr1_sum\.wav$", (50, 91), True),
    ("horn", "French horn", "Brass/F Horn/sus", r"_v2_1\.wav$", (34, 77), True),
    ("piano", "Piano", "Keys/Upright Piano", r"Player_dyn2_rr1_0(0[0-9]|[1-4][0-9])\.wav$", (21, 108), False),
    ("harp", "Harp", "Strings/Harp", r"_mf\.wav$", (24, 103), False),
    ("marimba", "Marimba", "Percussion/Marimba", r"loud_01\.wav$", (45, 96), False),
    ("pizz", "Pizzicato strings", "Strings/Violin Section/Pizz", r"_v2_rr1\.wav$", (55, 96), False),
    ("xylophone", "Xylophone", "Percussion/Xylo", r"\.wav$", (65, 108), False),
    ("glockenspiel", "Glockenspiel", "Percussion/Glock", r"\.wav$", (79, 108), False),
    ("timpani", "Timpani", "Percussion/Timpani", r"_Hit_v3_rr1_Sum\.wav$", (34, 50), False),
    ("bassdrum", "Bass drum", "VSCO 1 Percussion/drums/bass", r"/bdrum_f_1\.wav$", (0, 127), False, True),
    ("snaredrum", "Snare drum", "VSCO 1 Percussion/drums/snare", r"/snare_f\.wav$", (0, 127), False, True),
    ("bongos", "Bongos", "VSCO 1 Percussion/drums/other", r"/(Low|High)Bongo1\.wav$", (0, 127), False, True),
    ("cymbal", "Cymbal", "VSCO 1 Percussion/varMetal/Cymbals", r"/crash_hit_mp_loose\.wav$", (0, 127), False, True),
]


def measure_root(y: np.ndarray) -> float | None:
    import librosa
    seg = y[int(0.15 * SR): int(1.4 * SR)].astype(np.float32)
    if len(seg) < 4096:
        seg = y.astype(np.float32)
    f0, vflag, _ = librosa.pyin(seg, fmin=25, fmax=4500, sr=SR, frame_length=4096, hop_length=512)
    v = f0[vflag] if vflag is not None else np.array([])
    if len(v) < 5:
        return None
    return float(69 + 12 * np.log2(np.median(v) / 440))


def prepare(raw: bytes, sustained: bool) -> np.ndarray:
    x, sr = sf.read(io.BytesIO(raw), dtype="float64", always_2d=True)
    y = x.mean(axis=1)  # same instrument on both mics: a plain sum keeps the tone
    if sr != SR:
        y = soxr.resample(y, sr, SR, quality="VHQ")
    y = y - np.mean(y)
    pk = np.max(np.abs(y)) or 1.0
    start = int(np.argmax(np.abs(y) > pk * 10 ** (-45 / 20)))
    start = max(0, start - int(0.003 * SR))
    y = y[start:start + int(MAX_SEC * SR)].copy()
    fade = int((0.25 if sustained else 0.5) * SR)
    if len(y) > fade:
        y[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade)) ** 2
    return y


def main():
    tree = get_json("https://api.github.com/repos/sgossner/VSCO-2-CE/git/trees/master?recursive=1",
                    cache_name="vsco-tree.json")
    index = {"source": "VSCO 2 Community Edition (CC0)", "url": "https://github.com/sgossner/VSCO-2-CE",
             "sampleRate": SR, "instruments": []}
    for iid, label, folder, pattern, (lo, hi), sustained, *rest in INSTRUMENTS:
        unpitched = bool(rest and rest[0])
        files = sorted(x["path"] for x in tree["tree"]
                       if x["type"] == "blob" and x["path"].startswith(folder + "/") and re.search(pattern, x["path"]))
        if unpitched:
            files.sort(key=lambda f: ("High" in f, f))  # low drum first
        log(f"\n== {label}: {len(files)} candidate files")
        zones = []
        for path in files:
            raw = get_bytes(RAW + urllib.parse.quote(path), "vsco-" + path.replace("/", "_"))
            y = prepare(raw, sustained)
            if unpitched:
                # drums: no pitch to measure; low sounds first, spread around middle C for zone choice
                zones.append((60.0 + 7 * len(zones), y, path))
                continue
            root = measure_root(y)
            if root is None or not lo - 3 <= root <= hi + 3:
                log(f"   skip {Path(path).name}: pitch {root}")
                continue
            zones.append((root, y, path))
        # one zone every ~4 semitones keeps every note within 2 semitones of a real sample
        zones.sort(key=lambda z: z[0])
        kept = []
        for z in zones:
            if not kept or z[0] - kept[-1][0] >= 3.5:
                kept.append(z)
        d = OUT / iid
        d.mkdir(parents=True, exist_ok=True)
        peak = max(np.max(np.abs(z[1])) for z in kept)
        out = []
        for k, (root, y, path) in enumerate(kept):
            name = f"{k:02d}.wav"
            sf.write(d / name, y * (10 ** (-1 / 20) / peak), SR, subtype="PCM_24", format="WAV")
            out.append({"file": name, "root": round(root, 2), "source": path})
            log(f"   {name} root {root:6.2f}  {Path(path).name}")
        index["instruments"].append({"id": iid, "label": label, "range": [lo, hi], "sustained": sustained,
                                     "unpitched": unpitched, "zones": out})
    (OUT / "index.json").write_text(json.dumps(index, indent=1))
    log(f"\nWrote {len(index['instruments'])} instruments to {OUT}")


if __name__ == "__main__":
    main()

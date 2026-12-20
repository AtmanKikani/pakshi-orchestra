"""Build offline bird instrument packs for Pakshi Orchestra.

For each species in a region (eBird species list, ranked by recent sightings):
  1. pick the best remixable Xeno-canto recordings (lossless originals first, no ND licences)
  2. decode once to float, resample to 48 kHz with soxr VHQ, cut clean call units
  3. measure pitch, attack and noisiness, score roles, write 24-bit WAV (never lossy)
  4. turn the best phrase into a MIDI motif (Basic Pitch, pYIN fallback)
  5. fetch a CC-licensed photo from iNaturalist with its credit

Output goes to app/assets/packs/<speciesCode>/ plus app/assets/packs/index.json.
Usage: .venv/bin/python tools/packbuilder/build_packs.py --region Vadodara --limit 24
"""
from __future__ import annotations

import argparse
import io
import json
import os
import re
import sys
import time
from pathlib import Path

import numpy as np
import requests
import soundfile as sf
import soxr
from dotenv import load_dotenv
from scipy import signal

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / "tools" / "cache"
OUT = ROOT / "app" / "assets" / "packs"
SR = 48_000
UA = {"User-Agent": "PakshiOrchestra/0.1 (personal prototype; github.com/AtmanKikani)"}

load_dotenv(ROOT / ".env")
XC_KEY = os.environ.get("XC_API_KEY", "").strip()
EBIRD_KEY = os.environ.get("EBIRD_API_KEY", "").strip()

# Birds from the concept design, always included when they occur in the region list.
PRIORITY = [
    "Psilopogon haemacephalus", "Centropus sinensis", "Eudynamys scolopaceus",
    "Pycnonotus cafer", "Acridotheres tristis", "Cinnyris asiaticus",
    "Halcyon smyrnensis", "Pavo cristatus",
    # resident garden singers around Vadodara, good instruments
    "Copsychus saularis", "Orthotomus sutorius", "Vanellus indicus", "Dicrurus macrocercus",
    "Psittacula krameri", "Argya striata", "Passer domesticus", "Saxicoloides fulicatus",
    "Prinia socialis", "Ocyceros birostris", "Athene brama", "Spilopelia senegalensis",
]
QUALITY_RANK = {"A": 0, "B": 1, "C": 2, "D": 3, "E": 4}


def log(*a):
    print(*a, flush=True)


def get_json(url, params=None, headers=None, cache_name=None):
    if cache_name:
        p = CACHE / "json" / cache_name
        if p.exists():
            return json.loads(p.read_text())
    for attempt in range(4):
        r = requests.get(url, params=params, headers={**UA, **(headers or {})}, timeout=60)
        if r.status_code == 429 or r.status_code >= 500:
            time.sleep(2 ** attempt)
            continue
        r.raise_for_status()
        data = r.json()
        if cache_name:
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(json.dumps(data))
        return data
    r.raise_for_status()


def get_bytes(url, cache_name):
    p = CACHE / "files" / cache_name
    if p.exists():
        return p.read_bytes()
    for attempt in range(6):  # this connection drops often; retry with backoff
        try:
            r = requests.get(url, headers=UA, timeout=180)
            r.raise_for_status()
            break
        except (requests.ConnectionError, requests.Timeout, requests.exceptions.ChunkedEncodingError) as e:
            if attempt == 5:
                raise
            log(f"   retry {attempt + 1} after {type(e).__name__}")
            time.sleep(3 * 2 ** attempt)
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_bytes(r.content)
    return r.content


# ---------------------------------------------------------------- eBird

def ebird(path, cache_name=None, **params):
    if not EBIRD_KEY:
        sys.exit("EBIRD_API_KEY is empty in .env")
    return get_json(f"https://api.ebird.org/v2/{path}", params,
                    {"X-eBirdApiToken": EBIRD_KEY}, cache_name)


def find_region(name: str, parent="IN-GJ") -> str:
    regions = ebird(f"ref/region/list/subnational2/{parent}", f"regions-{parent}.json")
    for r in regions:
        if r["name"].lower().startswith(name.lower()):
            return r["code"]
    sys.exit(f"No eBird district named {name} under {parent}: {[r['name'] for r in regions]}")


def region_species(region: str, limit: int):
    codes = ebird(f"product/spplist/{region}", f"spplist-{region}.json")
    tax = ebird("ref/taxonomy/ebird", f"taxonomy-{region}.json", fmt="json",
                species=",".join(codes))
    tax = {t["speciesCode"]: t for t in tax if t.get("category") == "species"}
    # Rank by how often each species shows up in recent checklists (last 30 days).
    recent = ebird(f"data/obs/{region}/recent", f"recent-{region}.json", back=30, maxResults=10000)
    seen = {}
    for o in recent:
        seen[o["speciesCode"]] = seen.get(o["speciesCode"], 0) + 1
    ranked = sorted(tax.values(), key=lambda t: (
        t["sciName"] not in PRIORITY, -seen.get(t["speciesCode"], 0), t["taxonOrder"]))
    return ranked[:limit], seen


# ---------------------------------------------------------------- Xeno-canto

def xc_search(sci: str):
    if not XC_KEY:
        sys.exit("XC_API_KEY is empty in .env")
    gen, sp = sci.lower().split()[:2]
    recs, page = [], 1
    while page <= 3:
        data = get_json("https://xeno-canto.org/api/3/recordings",
                        {"query": f'gen:{gen} sp:{sp} grp:birds', "key": XC_KEY, "per_page": 200, "page": page},
                        cache_name=f"xc-{gen}-{sp}-{page}.json")
        recs += data.get("recordings", [])
        if page >= int(data.get("numPages", 1)):
            break
        page += 1
    return recs


def length_s(s: str) -> float:
    parts = [float(x) for x in str(s).split(":")]
    return sum(v * 60 ** i for i, v in enumerate(reversed(parts)))


def remixable(rec) -> bool:
    lic = (rec.get("lic") or "").lower()
    return "creativecommons" in lic and "-nd" not in lic and "/nd" not in lic


def rank_recordings(recs):
    """Lossless, high-rate, top-quality, clean (no background birds), India first."""
    ok = []
    for r in recs:
        if not remixable(r) or not r.get("file"):
            continue
        q = QUALITY_RANK.get(r.get("q", "E"), 4)
        if q > 1:
            continue
        L = length_s(r.get("length", "0"))
        if not 2 <= L <= 120:
            continue
        name = (r.get("file-name") or "").lower()
        lossless = name.endswith((".wav", ".wav"))
        smp = int(r.get("smp") or 0)
        also = [a for a in (r.get("also") or []) if a]
        score = (q * 4 + (0 if lossless else 3) + (0 if smp >= 44100 else 2)
                 + min(len(also), 3) + (0 if r.get("cnt") == "India" else 1))
        ok.append((score, r))
    ok.sort(key=lambda x: x[0])
    return [r for _, r in ok]


def pick_recordings(recs, n=3):
    """Best few, trying to cover both song and call types."""
    picked, kinds = [], set()
    for r in recs:
        t = (r.get("type") or "").lower()
        kind = "song" if "song" in t else "call" if "call" in t else "other"
        if kind in kinds and len(picked) < n - 1 and any(k not in kinds for k in ("song", "call")):
            continue
        picked.append(r)
        kinds.add(kind)
        if len(picked) == n:
            break
    return picked


# ---------------------------------------------------------------- audio

def load_audio(raw: bytes) -> tuple[np.ndarray, int]:
    x, sr = sf.read(io.BytesIO(raw), dtype="float64", always_2d=True)
    # Pick the louder channel rather than averaging, to avoid phase cancellation in stereo rigs.
    ch = int(np.argmax(np.sqrt((x ** 2).mean(axis=0))))
    return x[:, ch], sr


def to_48k(x: np.ndarray, sr: int) -> np.ndarray:
    if sr == SR:
        return x
    return soxr.resample(x, sr, SR, quality="VHQ")


def highpass(x: np.ndarray, fc=250.0) -> np.ndarray:
    sos = signal.butter(4, fc, btype="highpass", fs=SR, output="sos")
    return signal.sosfiltfilt(sos, x)  # zero-phase: keeps the attack intact


def find_units(x: np.ndarray, max_units=8):
    hop = 240  # 5 ms
    frame = 960
    pad = np.pad(x, (frame // 2, frame // 2))
    idx = np.arange(0, len(x), hop)
    rms = np.array([np.sqrt(np.mean(pad[i:i + frame] ** 2)) for i in idx]) + 1e-12
    db = 20 * np.log10(rms)
    live = db[db > -100]  # ignore digital silence padding when estimating the noise floor
    if len(live) < 20:
        return [], -100.0
    floor = np.percentile(live, 15)
    peak = np.percentile(live, 99.5)
    if peak - floor < 12:  # too noisy to cut cleanly
        return [], floor
    thr = floor + max(10.0, (peak - floor) * 0.35)
    on = db > thr
    segs, i = [], 0
    while i < len(on):
        if on[i]:
            j = i
            while j < len(on) and (on[j] or (j + 12 < len(on) and on[j:j + 12].any())):  # bridge <60 ms gaps
                j += 1
            segs.append((i, j))
            i = j
        else:
            i += 1
    # Continuous song: split long runs at their quietest points into pieces of at most ~1.2 s.
    max_fr = int(1.2 * SR / hop)
    split = []
    for a, b in segs:
        while b - a > max_fr:
            lo = a + max_fr // 3
            cut = lo + int(np.argmin(db[lo:a + max_fr]))
            split.append((a, cut))
            a = cut
        split.append((a, b))
    units = []
    tail_db = floor + max(4.0, (thr - floor) * 0.4)
    for a, b in split:
        # extend a little to where the envelope falls back near the floor, so tails are not clipped
        k = 0
        while a > 0 and db[a - 1] > tail_db and k < 10:
            a -= 1
            k += 1
        k = 0
        while b < len(db) - 1 and db[b] > tail_db and k < 40:
            b += 1
            k += 1
        dur = (b - a) * hop / SR
        if not 0.05 <= dur <= 2.0:
            continue
        seg_peak = db[a:b].max()
        units.append({"start": a * hop, "end": min(len(x), b * hop), "snr": float(seg_peak - floor)})
    units.sort(key=lambda u: -u["snr"])
    # keep variety: drop units that overlap a better one
    kept = []
    for u in units:
        if all(u["end"] <= k["start"] or u["start"] >= k["end"] for k in kept):
            kept.append(u)
        if len(kept) == max_units:
            break
    return kept, floor


def features(y: np.ndarray):
    import librosa
    env = np.abs(signal.hilbert(y))
    if len(env) > 97:
        env = signal.savgol_filter(env, 97, 2)  # ~2 ms smoothing keeps the attack shape
    pk = float(env.max()) or 1e-9
    onset = int(np.argmax(env > 0.1 * pk))
    reach = int(np.argmax(env > 0.9 * pk))
    attack_ms = max(0, reach - onset) / SR * 1000
    hop = 256
    f0, vflag, vprob = librosa.pyin(y.astype(np.float32), fmin=150, fmax=9000, sr=SR,
                                    frame_length=2048, hop_length=hop)
    rms = librosa.feature.rms(y=y.astype(np.float32), frame_length=2048, hop_length=hop)[0]
    n = min(len(rms), len(vprob))
    loud = rms[:n] > rms[:n].max() * 0.1  # frames within 20 dB of the loudest
    voicing = float(np.nanmean(vprob[:n][loud])) if loud.any() else 0.0
    voiced = f0[:n][loud & vflag[:n]] if vflag is not None else np.array([])
    pitched = len(voiced) >= 3 and voicing > 0.3
    if pitched:
        hz = float(np.median(voiced))
        cents_spread = float(np.std(1200 * np.log2(voiced / hz)))
    else:
        spec = np.abs(np.fft.rfft(y * np.hanning(len(y))))
        hz = float(np.fft.rfftfreq(len(y), 1 / SR)[np.argmax(spec)])
        cents_spread = 1200.0
    midi = 69 + 12 * np.log2(max(hz, 1) / 440)
    return {
        "durationMs": round(len(y) / SR * 1000),
        "attackMs": round(attack_ms, 1),
        "flatness": round(_ramp(voicing, 0.2, 0.7), 3),  # noisiness: 1 when pYIN finds no clear pitch
        "pitched": bool(pitched),
        "rootHz": round(hz, 2),
        "rootMidi": round(float(midi), 2),
        "pitchSpreadCents": round(cents_spread, 1),
    }


def _ramp(v, full, zero):
    """1 at `full`, 0 at `zero`, linear between (either direction)."""
    t = (v - zero) / (full - zero)
    return float(min(1.0, max(0.0, t)))


def role_scores(f):
    dur, att, noise, hz = f["durationMs"], f["attackMs"], f["flatness"], f["rootHz"]
    tonal = (1 - noise) * _ramp(f["pitchSpreadCents"], 80, 600)
    low = _ramp(np.log2(max(hz, 50)), np.log2(600), np.log2(1600))
    s = {
        "percussion": 0.55 * _ramp(dur, 120, 600) + 0.45 * _ramp(att, 8, 60),
        "bass": low * (0.6 + 0.4 * tonal),
        "melody": tonal * (0.5 + 0.5 * _ramp(dur, 400, 80) * _ramp(dur, 400, 2500)) * (1 - 0.5 * low),
        "texture": 0.6 * noise + 0.4 * _ramp(f["pitchSpreadCents"], 900, 150),
    }
    return {k: round(float(v), 3) for k, v in s.items()}


def finish_unit(y: np.ndarray) -> np.ndarray:
    y = y - np.mean(y)
    n_in, n_out = int(0.003 * SR), int(0.025 * SR)
    if len(y) > n_in + n_out:
        y[:n_in] *= np.sin(np.linspace(0, np.pi / 2, n_in)) ** 2
        y[-n_out:] *= np.cos(np.linspace(0, np.pi / 2, n_out)) ** 2
    pk = np.max(np.abs(y))
    return y * (10 ** (-1 / 20) / pk) if pk > 0 else y  # peak to -1 dBFS, no limiter


def write_wav(path: Path, y: np.ndarray):
    # 24-bit PCM WAV: lossless, and the app can decode it without a codec
    sf.write(path, y.astype(np.float64), SR, subtype="PCM_24", format="WAV")


# ---------------------------------------------------------------- MIDI motif

def motif_from_audio(y: np.ndarray, path_tmp: Path):
    """Notes as [startSec, durSec, midi, velocity]; transposed later per role in the app."""
    notes = []
    try:
        from basic_pitch.inference import predict
        from basic_pitch import ICASSP_2022_MODEL_PATH
        write_wav(path_tmp, y)
        _, _, events = predict(str(path_tmp), ICASSP_2022_MODEL_PATH,
                               onset_threshold=0.5, frame_threshold=0.3, minimum_note_length=40)
        notes = [[round(s, 3), round(e - s, 3), int(p), round(float(a), 2)] for s, e, p, a, *_ in events]
    except Exception as e:  # model missing or call above its range
        log("   basic-pitch skipped:", type(e).__name__, e)
    finally:
        path_tmp.unlink(missing_ok=True)
    if len(notes) >= 3:
        return sorted(notes)[:32], "basic-pitch"
    notes = []
    import librosa
    f0, vflag, _ = librosa.pyin(y.astype(np.float32), fmin=150, fmax=9000, sr=SR, frame_length=2048, hop_length=480)
    t = librosa.times_like(f0, sr=SR, hop_length=480)
    midi = np.where(vflag, 69 + 12 * np.log2(np.nan_to_num(f0, nan=440) / 440), np.nan)
    cur = None
    for ti, m in zip(t, midi):
        q = None if np.isnan(m) else int(round(m))
        if cur and (q is None or abs(q - cur[2]) >= 1):
            if ti - cur[0] >= 0.04:
                notes.append([round(cur[0], 3), round(ti - cur[0], 3), cur[2], 0.8])
            cur = None
        if q is not None and cur is None:
            cur = [ti, 0, q]
    return sorted(notes)[:32], "pyin"


# ---------------------------------------------------------------- photos

def inat_photo(sci: str, dest: Path):
    data = get_json("https://api.inaturalist.org/v1/taxa", {"q": sci, "rank": "species", "per_page": 1},
                    cache_name=f"inat-{sci.replace(' ', '_')}.json")
    if not data["results"]:
        return None
    t = data["results"][0]
    photos = [t.get("default_photo")] + [p.get("photo") for p in t.get("taxon_photos", [])]
    if not any(p and p.get("license_code") for p in photos):
        full = get_json(f"https://api.inaturalist.org/v1/taxa/{t['id']}", cache_name=f"inat-id-{t['id']}.json")
        photos += [p.get("photo") for p in full["results"][0].get("taxon_photos", [])]
    if not any(p and p.get("license_code") and "nd" not in p["license_code"] for p in photos):
        obs = get_json("https://api.inaturalist.org/v1/observations",
                       {"taxon_id": t["id"], "photo_license": "cc0,cc-by,cc-by-nc,cc-by-sa,cc-by-nc-sa",
                        "quality_grade": "research", "order_by": "votes", "per_page": 5},
                       cache_name=f"inat-obs-{t['id']}.json")
        for o in obs.get("results", []):
            photos += [ph for ph in o.get("photos", []) if ph.get("license_code")]
    for p in photos:
        if p and p.get("license_code") and "nd" not in p["license_code"]:
            url = p.get("medium_url") or p["url"].replace("square", "medium")
            dest.write_bytes(get_bytes(url, f"inat-{p['id']}.jpg"))
            return {"credit": p["attribution"], "license": p["license_code"],
                    "source": f"https://www.inaturalist.org/photos/{p['id']}",
                    "wikipedia": t.get("wikipedia_url"), "inatTaxonId": t["id"],
                    "status": (t.get("conservation_status") or {}).get("status_name")}
    return None


# ---------------------------------------------------------------- main

# ---------------------------------------------------------------- intonation

def contour(y: np.ndarray, root_hz: float):
    """The call's intonation: pitch in cents around its root and loudness, every 5 ms.
    Instruments in the app follow this to play "in the style" of the call."""
    import librosa
    hop = 240
    f0, vflag, _ = librosa.pyin(y.astype(np.float32), fmin=100, fmax=10000, sr=SR, frame_length=2048, hop_length=hop)
    rms = librosa.feature.rms(y=y.astype(np.float32), frame_length=960, hop_length=hop)[0]
    n = min(len(f0), len(rms))
    f0, vflag, rms = f0[:n], vflag[:n], rms[:n]
    amp = rms / (rms.max() or 1)
    loud = amp > 0.1
    cents = np.full(n, np.nan)
    ok = vflag & loud & np.isfinite(f0)
    cents[ok] = 1200 * np.log2(f0[ok] / root_hz)
    pitched = ok.sum() >= max(3, 0.2 * loud.sum())
    if not pitched:
        cents[:] = 0.0
    else:
        idx = np.arange(n)
        cents = np.interp(idx, idx[ok], cents[ok])  # hold and bridge across unvoiced frames
        from scipy.ndimage import median_filter
        cents = median_filter(cents, size=5, mode="nearest")  # removes single-frame octave slips
        cents = np.clip(cents, -2400, 2400)
    return {"hop": hop / SR, "pitched": bool(pitched),
            "cents": [int(round(c)) for c in cents], "amp": [int(round(a * 100)) for a in amp]}


def write_call_midi(path: Path, unit: dict):
    """One call as a MIDI file: a single note whose pitch bends (range 24 semitones)
    and expression (CC11) follow the call, so any instrument can play its intonation."""
    import mido
    c = unit["contour"]
    mid = mido.MidiFile(ticks_per_beat=480)
    tr = mido.MidiTrack()
    mid.tracks.append(tr)
    tr.append(mido.MetaMessage("set_tempo", tempo=500000))  # 120 BPM: 1 tick = 1.04 ms
    tr.append(mido.MetaMessage("track_name", name=path.stem))
    for cc, v in ((101, 0), (100, 0), (6, 24), (38, 0)):  # RPN 0: bend range +-24 semitones
        tr.append(mido.Message("control_change", control=cc, value=v))
    root = unit["rootMidi"]
    note = int(min(127, max(0, round(root))))
    offset = (root - note) * 100
    ticks_per_s = 960
    step = c["hop"]
    tr.append(mido.Message("control_change", control=11, value=int(c["amp"][0] * 1.27)))
    tr.append(mido.Message("note_on", note=note, velocity=100))
    last_t, last_bend, last_cc = 0, None, None
    for i, (ct, a) in enumerate(zip(c["cents"], c["amp"])):
        t = int(round(i * step * ticks_per_s))
        bend = int(max(-8192, min(8191, (ct + offset) / 2400 * 8191)))
        cc = int(a * 1.27)
        if i % 2 == 0 and (bend != last_bend or cc != last_cc):  # every 10 ms when something changes
            dt = t - last_t
            if bend != last_bend:
                tr.append(mido.Message("pitchwheel", pitch=bend, time=dt))
                dt = 0
            if cc != last_cc:
                tr.append(mido.Message("control_change", control=11, value=cc, time=dt))
            last_t, last_bend, last_cc = t, bend, cc
    end = int(round(len(c["cents"]) * step * ticks_per_s))
    tr.append(mido.Message("note_off", note=note, velocity=0, time=max(0, end - last_t)))
    path.parent.mkdir(parents=True, exist_ok=True)
    mid.save(path)


def add_intonation(meta, pack_dir: Path):
    for u in meta["units"]:
        if "contour" not in u:
            y, _ = sf.read(pack_dir / u["file"], dtype="float64")
            u["contour"] = contour(y, u["rootHz"])
        write_call_midi(ROOT / "midi" / meta["code"] / (Path(u["file"]).stem + ".mid"), u)


def summarise(meta):
    """Species role scores: mean of the better half of its calls, so one odd call
    doesn't decide. Texture is the fallback part, so it has to win clearly."""
    roles = {}
    for k in ("percussion", "bass", "melody", "texture"):
        v = sorted((u["roles"][k] for u in meta["units"]), reverse=True)
        roles[k] = round(float(np.mean(v[:max(1, len(v) // 2)])), 3)
    meta["roleScores"] = roles
    weighted = {**roles, "texture": roles["texture"] * 0.75}
    meta["suggestedRole"] = max(weighted, key=weighted.get)


def index_row(meta):
    return {"code": meta["code"], "common": meta["common"], "scientific": meta["scientific"],
            "family": meta.get("family"), "suggestedRole": meta["suggestedRole"], "units": len(meta["units"]),
            "photo": "photo" in meta, "recentSightings": meta.get("recentSightings", 0)}


def refresh(region_name, region_code):
    """Recompute summaries and retry missing photos for packs already built (no audio work)."""
    recent = CACHE / "json" / f"recent-{region_code}.json"
    seen = {}
    for o in json.loads(recent.read_text()) if recent.exists() else []:
        seen[o["speciesCode"]] = seen.get(o["speciesCode"], 0) + 1
    index = []
    for mp in sorted(OUT.glob("*/meta.json")):
        meta = json.loads(mp.read_text())
        meta["recentSightings"] = seen.get(meta["code"], meta.get("recentSightings", 0))
        summarise(meta)
        add_intonation(meta, mp.parent)
        if "motif" in meta:
            meta["motif"]["notes"] = sorted(meta["motif"]["notes"])
        if "photo" not in meta:
            photo = inat_photo(meta["scientific"], mp.parent / "photo.jpg")
            if photo:
                meta["photo"] = {"file": "photo.jpg", **photo}
        mp.write_text(json.dumps(meta, indent=1, ensure_ascii=False))
        index.append(index_row(meta))
        log(f"{meta['common']:28} {meta['suggestedRole']:10} photo={'photo' in meta} seen={meta['recentSightings']}")
    rank = {n: i for i, n in enumerate(PRIORITY)}
    index.sort(key=lambda r: (rank.get(r["scientific"], 999), r["common"]))
    write_index(index, region_name, region_code)


def write_index(index, region_name, region_code):
    (OUT / "index.json").write_text(json.dumps(
        {"region": region_name, "regionCode": region_code, "builtAt": time.strftime("%Y-%m-%d"),
         "sampleRate": SR, "format": "WAV 24-bit mono", "species": index}, indent=1, ensure_ascii=False))


def build_species(t, seen):
    code, sci = t["speciesCode"], t["sciName"]
    d = OUT / code
    (d / "units").mkdir(parents=True, exist_ok=True)
    log(f"\n== {t['comName']} ({sci})")
    recs = pick_recordings(rank_recordings(xc_search(sci)))
    if not recs:
        log("   no remixable A/B recordings, skipped")
        return None
    meta = {"code": code, "common": t["comName"], "scientific": sci,
            "family": t.get("familyComName"), "familySci": t.get("familySciName"),
            "recentSightings": seen.get(code, 0), "recordings": [], "units": []}
    best_phrase = None
    for r in recs:
        raw = get_bytes(r["file"], f"XC{r['id']}{Path(r.get('file-name') or '.mp3').suffix.lower()}")
        try:
            x, sr = load_audio(raw)
        except Exception as e:
            log("   decode failed", r["id"], e)
            continue
        x = highpass(to_48k(x, sr))
        units, _ = find_units(x)
        log(f"   XC{r['id']} q{r['q']} {r.get('type')} {sr} Hz {Path(r.get('file-name','')).suffix} -> {len(units)} units")
        meta["recordings"].append({
            "xc": r["id"], "recordist": r.get("rec"), "license": r.get("lic"), "type": r.get("type"),
            "quality": r.get("q"), "place": r.get("loc"), "country": r.get("cnt"), "date": r.get("date"),
            "originalFormat": Path(r.get("file-name") or "").suffix.lstrip("."), "originalRate": sr,
            "url": f"https://xeno-canto.org/{r['id']}"})
        for k, u in enumerate(units[:6]):
            y = finish_unit(x[u["start"]:u["end"]].copy())
            f = features(y)
            name = f"XC{r['id']}_{k:02d}.wav"
            write_wav(d / "units" / name, y)
            meta["units"].append({"file": f"units/{name}", "xc": r["id"], "snr": round(u["snr"], 1),
                                  **f, "roles": role_scores(f)})
        if best_phrase is None and units:
            # phrase = the 8 s window around the strongest unit, for the motif
            c = units[0]["start"]
            a = max(0, c - SR)
            best_phrase = (r["id"], x[a:a + 8 * SR])
    if not meta["units"]:
        return None
    if best_phrase is not None:
        notes, how = motif_from_audio(finish_unit(best_phrase[1].copy()), d / "_tmp.wav")
        meta["motif"] = {"xc": best_phrase[0], "method": how, "notes": notes}
    photo = inat_photo(sci, d / "photo.jpg")
    if photo:
        meta["photo"] = {"file": "photo.jpg", **photo}
    summarise(meta)
    add_intonation(meta, d)
    (d / "meta.json").write_text(json.dumps(meta, indent=1, ensure_ascii=False))
    return index_row(meta)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--region", default="Vadodara")
    ap.add_argument("--state", default="IN-GJ")
    ap.add_argument("--limit", type=int, default=24)
    ap.add_argument("--refresh", action="store_true", help="re-summarise built packs and retry photos only")
    a = ap.parse_args()
    region = find_region(a.region, a.state)
    if a.refresh:
        return refresh(a.region, region)
    log("region", a.region, region)
    species, seen = region_species(region, a.limit)
    OUT.mkdir(parents=True, exist_ok=True)
    index = []
    for t in species:
        try:
            row = build_species(t, seen)
        except Exception as e:
            log("   FAILED", t["sciName"], type(e).__name__, e)
            row = None
        if row:
            index.append(row)
    write_index(index, a.region, region)
    log(f"\nBuilt {len(index)} species into {OUT}")


if __name__ == "__main__":
    main()

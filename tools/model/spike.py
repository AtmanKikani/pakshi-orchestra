"""Spike: can SkyTNT midi-model (tv2o-medium, ONNX) continue a Pakshi sketch well and fast enough?

Takes a sketch project JSON (exported by tools/check/arrangement_check.dart), turns each bird lane
into a MIDI channel (drums on channel 10), primes the model with it, generates N more events on the
same channels only, and writes prime + continuation as MIDI. Prints events/second.

Usage: .venv/bin/python tools/model/spike.py sketch.json out.mid [events] [--int8]
"""
import json
import sys
import time
from pathlib import Path

import numpy as np
import onnxruntime as rt

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE / "src"))
import MIDI  # noqa: E402
from midi_tokenizer import MIDITokenizer  # noqa: E402

W = HERE / "weights"
PPQ = 480
GM = {"violin": 40, "strings": 48, "cello": 42, "flute": 73, "clarinet": 71, "horn": 60, "piano": 0,
      "harp": 46, "marimba": 12, "bird": 79}
DRUM = {"kick": 36, "snare": 38, "hat": 42}


def project_to_score(p):
    step = PPQ // 4
    tempo = int(60_000_000 / p["bpm"])
    tracks = [[["set_tempo", 0, tempo], ["time_signature", 0, 4, 2, 24, 8]]]
    channels = {}
    ch = 0
    for i, lane in enumerate(p["lanes"]):
        drum = lane["p"] in DRUM
        c = 9 if drum else ch
        if not drum:
            ch += 1
            if ch == 9:
                ch = 10
        channels[i] = c
        evs = [] if drum else [["patch_change", 0, c, GM.get(lane.get("snd", "bird"), 79)]]
        for n in lane["n"]:
            pitch = DRUM[lane["p"]] if drum else n["m"]
            if lane["p"] == "texture":
                continue  # raw calls carry no tune for the model
            evs.append(["note", n["s"] * step, max(1, n["l"]) * step, c, int(pitch), int(n["v"] * 127)])
        tracks.append(evs)
    return [PPQ] + tracks, channels


def load(int8):
    suffix = ".int8.onnx" if int8 else ".onnx"
    so = rt.SessionOptions()
    so.intra_op_num_threads = 4
    base = rt.InferenceSession(str(W / f"model_base{suffix}"), so, providers=["CPUExecutionProvider"])
    tok = rt.InferenceSession(str(W / f"model_token{suffix}"), so, providers=["CPUExecutionProvider"])
    cfg = json.loads((W / "config.json").read_text())["tokenizer"]
    tokenizer = MIDITokenizer(cfg["version"])
    tokenizer.set_optimise_midi(cfg["optimise_midi"])
    return base, tok, tokenizer


def softmax(x):
    x = x - x.max(-1, keepdims=True)
    e = np.exp(x)
    return e / e.sum(-1, keepdims=True)


def run(base, tok, tokenizer, prompt, n_events, allowed_channels, rng, temp=1.0, top_p=0.95, top_k=20):
    """Plain-numpy generation loop with KV caches (mirrors app_onnx.generate, batch 1)."""
    seq = prompt.tolist()
    past = {}
    base_in = {i.name: i for i in base.get_inputs()}
    tok_in = {i.name: i for i in tok.get_inputs()}
    x = np.asarray([seq], dtype=np.int64)
    out = []
    allowed = [tokenizer.parameter_ids["channel"][c] for c in allowed_channels]
    for _ in range(n_events):
        feeds = {"x": x}
        for name, inp in base_in.items():
            if name.startswith("past_key_values"):
                feeds[name] = past.get(name, np.zeros((1, inp.shape[1], 0, inp.shape[3]), np.float32))
        res = base.run(None, feeds)
        names = [o.name for o in base.get_outputs()]
        r = dict(zip(names, res))
        for k, v in r.items():
            if k.startswith("present"):
                past[k.replace("present", "past_key_values")] = v
        hidden = r["hidden"][:, -1:]
        toks = []
        tpast = {}
        event = None
        for i in range(tokenizer.max_token_seq):
            if i == 0:
                ids = [v for k, v in tokenizer.event_ids.items() if k in ("note",)]
            else:
                params = tokenizer.events[event]
                if i > len(params):
                    break
                pname = params[i - 1]
                ids = tokenizer.parameter_ids[pname]
                if pname == "channel":
                    ids = [t for t in ids if t in allowed]
            feeds = {"x": np.asarray([toks[-1:]] if i else [[]], dtype=np.int64).reshape(1, -1),
                     "hidden": hidden if i == 0 else np.zeros((1, 0, hidden.shape[2]), np.float32)}
            for name, inp in tok_in.items():
                if name.startswith("past_key_values"):
                    feeds[name] = tpast.get(name, np.zeros((1, inp.shape[1], 0, inp.shape[3]), np.float32))
            tres = dict(zip([o.name for o in tok.get_outputs()], tok.run(None, feeds)))
            for k, v in tres.items():
                if k.startswith("present"):
                    tpast[k.replace("present", "past_key_values")] = v
            logits = tres["y"][0, -1]
            mask = np.full_like(logits, -1e9)
            mask[ids] = 0
            p = softmax((logits + mask) / temp)
            order = np.argsort(-p)[:top_k]
            pp = p[order]
            keep = np.cumsum(pp) - pp < top_p
            pp = pp * keep
            pp /= pp.sum()
            t = int(rng.choice(order, p=pp))
            toks.append(t)
            if i == 0:
                event = tokenizer.id_events[t]
        row = toks + [tokenizer.pad_id] * (tokenizer.max_token_seq - len(toks))
        out.append(row)
        x = np.asarray([[row]], dtype=np.int64)
    return out


def main():
    src, dst = sys.argv[1], sys.argv[2]
    n = int(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3].isdigit() else 200
    int8 = "--int8" in sys.argv
    p = json.loads(Path(src).read_text())
    score, channels = project_to_score(p)
    base, tok, tokenizer = load(int8)
    prompt = np.asarray(tokenizer.tokenize(score), dtype=np.int64)
    print(f"prompt: {len(prompt)} events from {len(p['lanes'])} lanes, channels {sorted(set(channels.values()))}")
    rng = np.random.default_rng(7)
    t = time.time()
    gen = run(base, tok, tokenizer, prompt, n, sorted(set(channels.values())), rng)
    dt = time.time() - t
    print(f"generated {n} events in {dt:.1f} s = {n / dt:.1f} events/s ({'int8' if int8 else 'fp32'})")
    full = prompt.tolist() + gen
    mid = MIDI.score2midi(tokenizer.detokenize(full))
    Path(dst).write_bytes(mid)
    notes = [tokenizer.tokens2event(r) for r in gen]
    by_ch = {}
    for e in notes:
        if e[0] == "note":
            by_ch[e[4]] = by_ch.get(e[4], 0) + 1
    print("new notes per channel:", by_ch)


if __name__ == "__main__":
    main()

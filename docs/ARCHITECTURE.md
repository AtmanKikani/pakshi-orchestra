# Architecture (technical map for the agent)

## Big picture

```
 PC / laptop (offline, once per region)                Phone (Flutter app, offline)
 ──────────────────────────────────────                ──────────────────────────────────────────────
 eBird species list ─┐                                 assets/packs ─► Catalog ─► Walk (pick birds)
 Xeno-canto audio ───┼─► build_packs.py ─► app/assets/packs                      │
 iNaturalist photos ─┘   (48 kHz 24-bit call units,                               ▼
                          role scores, MIDI motif,                 Sketch: SketchGenerator + genre preset
                          5 ms intonation contour)                               │
 VSCO 2 CE ─► build_instruments.py ─► app/assets/instruments                    ▼
 SkyTNT midi-model ─► (int8) ─► app/assets/model                Extend: Arranger (rules)  +  AiArranger (ONNX)
                                                                    │   ◄── TO BE REPLACED (see ROADMAP)
                                                                    ▼
                                                       Studio (lanes, notes) ─► Renderer (Dart, isolate)
                                                                    │                 │
                                                                    ▼                 ▼
                                                       SQLite (tracks)      SoLoud 48 kHz playback,
                                                                            24-bit WAV / MIDI export
```

## App code (`app/lib/`)

| File | Role |
|---|---|
| `main.dart`, `app_state.dart` | App shell; app-wide state: catalogue, picked birds, favourites, open project. |
| `data/catalog.dart`, `catalog_loader.dart` | Reads `assets/packs/index.json` and each pack's `meta.json`; part-fit scores. |
| `data/instruments.dart` | Instrument definitions (VSCO 2 CE samples). |
| `data/store.dart` | SQLite: favourites and saved tracks (project JSON). |
| `data/xeno_canto.dart` | Live Xeno-canto search (`XC_API_KEY` via `--dart-define`), iNaturalist photos. |
| `music/model.dart` | Data model: parts (8, in four role families), lanes, notes, projects. |
| `music/genres.dart` | The 8 genre presets (tempo, scale, rhythm, effects). |
| `music/generator.dart` | `Theory`, `SketchGenerator`, the `NoteExtender` interface and `RuleExtender` (rules: **to remove**). |
| `music/arranger.dart` | Rule-based arranger: one shared harmonic plan, fixed section shapes (**the "templates" to remove**). |
| `music/ai_model.dart` | SkyTNT midi-model on ONNX Runtime: base transformer with KV cache + token model. |
| `music/midi_tokens.dart` | SkyTNT tokenizer v2 (tv2o) event vocabulary, ported to Dart. |
| `music/ai_arranger.dart` | Extends a sketch with the AI: arranger lays out form and drums, model writes melody and bass. Model unpacked from assets on first use. |
| `music/midi.dart` | MIDI export: every note carries the call's intonation as pitch bend (±24 semitones) and loudness as CC11. |
| `audio/renderer.dart` | Offline mixer: band-limited windowed-sinc resampling (Kaiser, 12 zero crossings), time-varying for intonation, 32-bit float mix, normalised to -1 dBFS, seamless loop tails. |
| `audio/engine.dart` | Owns SoLoud; plays rendered float WAV at 48 kHz with no resampling. |
| `audio/wav.dart` | WAV read/write (16/24/32-bit int, 32-bit float; 24-bit export with TPDF dither). |
| `ui/screens/*` | Walk, Sketch, Extend, Studio, Library, Bird detail, Tracks, pickers. |
| `ui/widgets/*` | Bird avatar (round photo), player bar, "Played by" sound chooser. |

## Tools (`tools/`)

| Path | Role |
|---|---|
| `env.sh` | Puts the project-local toolchain (Flutter, JDK 17, Android SDK) on PATH. |
| `build_apk.sh` | Release APK. `LITE=1` without the AI model; `PUBLIC=1` without keys. Copies int8 model from `tools/model/weights/`. Runs `sync_assets.py`. |
| `sync_assets.py` | Lists every asset folder in `pubspec.yaml` (Flutter asset folders aren't recursive). |
| `release.sh` | Creates a GitHub prerelease and uploads the APK (uses a token from `~/.git-credentials`; replace with `gh` on the Dell). |
| `packbuilder/build_packs.py` | Region → species (eBird) → best remixable recordings (Xeno-canto) → 48 kHz soxr VHQ, 250 Hz zero-phase high-pass, call units → features, role scores, Basic Pitch motif (pYIN fallback), intonation contour, per-call MIDI, iNaturalist photo. |
| `packbuilder/build_instruments.py` | Builds instrument packs from VSCO 2 CE, measuring every sample's pitch. |
| `model/fetch.sh`, `model/spike.py` | Download SkyTNT ONNX weights; test priming/continuation speed and quality on a sketch. |
| `check/*.dart` | Plain-Dart checks (render, arrangement, tokens) with a tiny test shim; run with `dart run`. |

## Not in git (by design)

`.env` (keys), `toolchain/`, `.venv/`, `tools/cache/`, `tools/model/weights/`, `tools/model/src/`, `app/assets/model/`,
`dist/`, `build/`. See [SETUP_DELL.md](SETUP_DELL.md) to recreate them.

## Extension point for the new engine

`NoteExtender` in `generator.dart` is the seam where a generator plugs in; `extend.dart` is the screen that calls it.
The redesign (see [ROADMAP.md](ROADMAP.md)) should replace both `RuleExtender` and the arranger-driven form in
`ai_arranger.dart` with a model that receives the bird motifs (and genre, and possibly a text prompt) and writes all
parts, while keeping the renderer, intonation instruments and Studio unchanged.

## Audio quality rules (do not regress)

- Source audio: lossless/high-bit-rate originals preferred; decode once; resample with soxr VHQ; never re-encode lossy.
- Pitch shifting: band-limited windowed sinc, cutoff lowered when shifting up (no aliasing).
- Mixing: 32-bit float, plain gain normalisation, no limiter/clipping. Export: 24-bit WAV, TPDF dither.
- Range: a call stays within two octaves down and a fifth up of its own pitch.
- Any change that touches sound should come with a rendered before/after MP3 for the owner to hear.

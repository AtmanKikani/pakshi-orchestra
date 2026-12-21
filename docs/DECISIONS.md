# Decisions and constraints

Newest first within each section. "Atman" = previous owner; these stand unless the new owner changes them.
When you change one, add a line here with the date and the reason.

## Constraints (the rules of the game)

- **Free and non-commercial.** No ads, no in-app purchases. This is what makes Xeno-canto's CC BY-NC recordings usable.
  If the app is ever monetised, every NC recording must be dropped.
- **No own server** if at all possible. Use free existing services only.
- **Everything on the device**: recordings, MIDI, projects. Offline wherever possible.
- **Users' own recordings stay local**, labelled by the user (auto-ID by other apps such as Merlin/BirdNET is fine).
- **Audio quality is the top priority.** Lossless or high-quality sources, careful resampling (soxr VHQ; band-limited
  windowed-sinc for pitch shifts), 32-bit float mixing, 24-bit export with dither, never re-encode to a lossy format
  inside the pipeline. Calls stay within two octaves down and a fifth up of their own pitch so they remain recognisable.
- **Clean, creative, curious UX.** Friendly for bird lovers; nothing should feel like a technical tool.
- **Android first**, iOS later.
- **API keys never in git.** The repo is public.

## Product decisions

| Date | Decision |
|---|---|
| 20 Dec 2026 | **Remove rule-based templates completely** in the next release. Birds are the *prior*, not the only sounds; the AI may add instruments. Open to a larger, possibly text-to-music, model. This reopens the earlier "no text prompts" decision. |
| 20 Dec 2026 | **Core vision clarified:** convert each call to MIDI capturing its pitch contour/intonation, then play it with real instruments (violin, strings, piano) as a "playing style". Keep the raw-sample (bird plays itself) mode too. |
| 20 Dec 2026 | AI model **bundled inside the APK** (rather than a separate public model repo). |
| 20 Dec 2026 | Repo made **public**; all releases public. Atman's Xeno-canto key was baked into the 0.4.0 APK (he accepted that risk); 0.4.1 is a keyless public build. |
| 20 Dec 2026 | Generation pipeline (now under revision): calls → MIDI (Basic Pitch) → motifs prime an on-device MIDI model (SkyTNT / MIDI-RWKV) + genre presets; instruments assigned in app. |
| 19 Dec 2026 | 8 parts (lead, arpeggio, pad, texture, bass, kick, snare, hi-hat) + user-made custom parts. Suggestions never lock a bird in: any bird can play any part, with a fit hint. |
| 19 Dec 2026 | Genre presets (tempo, scale/raga, rhythm, effects), user can save their own. |
| 19 Dec 2026 | Bird photos shown as small circles throughout the UI (iNaturalist/Wikimedia, credited). |
| 19 Dec 2026 | Start region: Vadodara, Gujarat. |
| 19 Dec 2026 | Prototype is single-user: use Atman's own Xeno-canto/eBird keys. Per-user keys only matter when scaling. |

## Data and licensing

- **Xeno-canto** for audio (API key required since Oct 2025). Exclude ND licences. Clips under SA (share-alike) mean
  exports that use them carry SA too. Credit every recordist (done in the app and in exports).
- **eBird / Clements** for species lists and names.
- **Macaulay Library**: paid commercial licence, no public API; not used. **Freesound**: non-commercial unless
  negotiated; not used.
- xeno-canto.org and ebird.org block automated web page fetches (bot check); use their APIs, not scraping.
- Instruments: VSCO 2 Community Edition (CC0). AI model: SkyTNT midi-model (Apache 2.0).

## Technical decisions

- Flutter (Dart) app; SoLoud audio engine (`flutter_soloud`) at 48 kHz; SQLite storage.
- Audio is rendered offline in Dart (`app/lib/audio/renderer.dart`), not by a real-time synth, for quality.
- AI runs with ONNX Runtime on the phone; the model is shrunk to int8 (237 MB, about 3x faster).
- Everything installs inside the project folder (`toolchain/`, `.venv/`), nothing system-wide.
- Builds and experiments must not depend on Atman's PC any more. The new machine is a Dell Latitude 7480
  (i7-7600U, 32 GB RAM, Intel HD 620, no NVIDIA GPU, ~19 GB free disk). Heavy AI work goes to free Colab/Kaggle GPUs.

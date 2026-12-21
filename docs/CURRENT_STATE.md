# Current state (as of 21 December 2026)

## Releases

All are on https://github.com/AtmanKikani/pakshi-orchestra/releases and are public.

| Version | Date | What it added |
|---|---|---|
| 0.1.0 | 20 Dec | First test build: Walk, Sketch, Extend (rules), Studio, 24-bit export. |
| 0.1.1 | 20 Dec | 41 Vadodara birds; fixes. |
| 0.2.0 | 20 Dec | **Instruments in the bird's intonation**: violin, strings, cello, flute, clarinet, horn, piano, harp, marimba play with the call's glides and swells. Per-call MIDI files. |
| 0.3.0 | 20 Dec | Musical arranger (intro / verse / chorus / outro shapes), choose instruments before generating. |
| 0.3.1 | 20 Dec | Instrument choice saves on tap; percussion and more instruments (pizzicato strings, xylophone, glockenspiel, timpani, bass drum, snare, bongos, cymbal). |
| 0.4.0 | 20 Dec | **On-device AI composer** (SkyTNT midi-model, shrunk to 237 MB) bundled in the APK (377 MB). Writes melody and bass from the sketch while the arranger sets form and drums. Has Atman's Xeno-canto key built in. A 220 MB `-lite` APK without the AI is also attached. |
| 0.4.1 | 20 Dec | Same as 0.4.0 but built **without any API keys** (file `pakshi-orchestra-0.4.0-public.apk`); live Xeno-canto search is off, everything else works offline. |

The newest commit on `main` ("LITE builds without the AI model; include 32-bit arm") also adds 32-bit ARM
(`armeabi-v7a`) to the build. It has not been released as a numbered version yet.

## What works

- 41 Vadodara birds with cleaned calls (48 kHz, 24-bit), photos and credits, all inside the app (offline).
- The whole flow: Walk, Sketch (8 genres, Tuned/Raw), Played by (bird or instrument), Extend, Studio, Tracks.
- Instruments that follow the bird's pitch contour and loudness.
- WAV export (24-bit with dither) and MIDI export (one track per bird); per-call MIDI files in `midi/`.
- AI composer on the phone: about 60 to 75 seconds for a 2-minute piece on an emulator.
- Live Xeno-canto search in the Library (only in builds that include the key).

## What is not right yet

1. **Generation sounds rigid.** Extend relies on rule-based templates (`app/lib/music/arranger.dart`,
   `RuleExtender` in `generator.dart`), and the AI composer is fed those templates too. Atman's verdict: awkward,
   rigid, poor results. **Decision: remove the templates completely in the next release** (see [ROADMAP.md](ROADMAP.md)).
2. **Install failure on a OnePlus 12** (friend's phone, Android 14/15, fresh install):
   - 0.4.0 and 0.4.0-lite: "There was a problem parsing the package".
   - 0.1.0: installs fine.
   - 0.3.1: sent for testing, **result unknown**. If 0.3.1 installs, suspect the AI engine library (ONNX Runtime,
     added in 0.4.0). If not, suspect something between 0.1.0 and 0.3.1.
   - Already ruled out: file size (lite fails too), a corrupted upload (checksums match, signature verifies),
     the APK itself (a fresh install from the public link works on an Android 15 emulator, and as an update on
     Atman's phone).
   - Still worth checking: 16 KB page alignment of native libraries (Android 15 devices), `extractNativeLibs`,
     signing scheme versions (v1/v2/v3), minimum/target SDK, and the debug signing key used for release builds.
3. **AI model files and some tooling aren't in git** (by design, they're large): `tools/model/weights/`,
   `tools/model/src/` (SkyTNT tokenizer source) and `app/assets/model/`. The int8 shrinking step was done by hand
   and is not scripted yet. See [SETUP_DELL.md](SETUP_DELL.md) for how to recreate them.
4. **Build scripts assume Atman's Linux PC** (`tools/model/fetch.sh` has his path hard-coded;
   `tools/release.sh` reads his saved GitHub credentials).
5. **Releases are signed with a debug key**, so every machine that builds the app will produce APKs that can't
   update over each other. A proper release signing key should be created and kept safe (not in git).
6. iPhone app: not started.

## The listening bake-off (unfinished)

Goal: decide by ear which AI approach should replace the templates. Using Atman's 4 test birds (Asian koel,
red-vented bulbul, greater coucal, coppersmith barbet):

| Option | Status |
|---|---|
| 1. Small on-device model, no templates, free to add instruments | **Done.** Samples in lo-fi, ambient and folk were shared with Atman (files `A-small-model-*.mp3` in the project's shared files; ask Atman for copies). |
| 2. MIDI-LLM (1B text-to-MIDI) with a text style plus bird motifs | **Not done.** The 3.4 GB model download on Atman's PC never completed. |
| 3. MusicGen-melody (audio model guided by the bird's actual sound) | **Not started.** |

## Where things are

| Thing | Location |
|---|---|
| App code | `app/lib/` (screens in `ui/screens/`, music logic in `music/`, sound engine in `audio/`) |
| Bird packs (sounds, photos, data) | `app/assets/packs/<species code>/` |
| Instrument samples (VSCO 2 CE, CC0) | `app/assets/instruments/` |
| Per-call MIDI | `midi/<species code>/` |
| Pack builder and instrument builder | `tools/packbuilder/` |
| AI model experiments | `tools/model/` |
| Quick checks (plain Dart tests) | `tools/check/` |
| Build an APK | `tools/build_apk.sh` (`LITE=1` without AI, `PUBLIC=1` without keys) |

# Pakshi Orchestra

An Android prototype (Flutter) that turns recorded bird calls into music. Every sound is a real bird call;
every arrangement is notes that trigger those calls, so the whole piece stays editable.

Single-user prototype. Starting region: Vadodara, Gujarat.

> **New here? Start with [docs/HANDOFF.md](docs/HANDOFF.md).** The project changed hands on 21 Dec 2026.
> Plain-language overview: [docs/PROJECT_OVERVIEW.md](docs/PROJECT_OVERVIEW.md) · Status:
> [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md) · Plan: [docs/ROADMAP.md](docs/ROADMAP.md) · Decisions:
> [docs/DECISIONS.md](docs/DECISIONS.md) · Laptop setup: [docs/SETUP_DELL.md](docs/SETUP_DELL.md) · Keys:
> [docs/API_KEYS.md](docs/API_KEYS.md) · Code map: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
>
> Note: the Extend step described below still uses rule-based templates; they are being removed (see the roadmap).

## How it works

1. **Packs (on the PC).** `tools/packbuilder/build_packs.py` takes the eBird species list for a district,
   ranks it by recent sightings, and for each species picks the best remixable Xeno-canto recordings
   (quality A/B, lossless originals and 44.1 kHz+ preferred, no ND licences, few background birds).
   Each file is decoded once, resampled to 48 kHz with soxr VHQ, high-passed with a zero-phase filter,
   and cut into clean call units written as 24-bit WAV. Nothing is ever re-encoded to a lossy format.
   Each unit gets pitch, attack and noisiness measurements and role scores
   (percussion, bass, melody, texture). The best phrase becomes a MIDI motif (Basic Pitch, with a pYIN
   fallback for calls above its range). A CC-licensed iNaturalist photo is saved with its credit.
2. **Walk.** Pick 4 to 8 birds you heard. Each gets a suggested part from its role scores.
3. **Sketch.** A genre preset (Lo-fi, Ambient, Raga, House, Jazz, Folk, Cinematic, Glitch) sets tempo,
   scale, rhythm and effects. Each bird plays its part; the lead plays the bird's own motif, snapped to the
   scale. Tuned or Raw switch. Any bird can play any part, with fit hints.
4. **Extend.** Grows the sketch into 30 s to 3 min with a Dawn, Chorus, Call + answer, Dusk shape and a
   wildness control, and offers three versions. This build uses the rule engine; the on-device MIDI
   model (SkyTNT or MIDI-RWKV) plugs in behind the same `NoteExtender` interface.
5. **Studio.** Lanes per bird, mute, volume, pan, swap call, edit notes per bar, see the source recording
   and its licence. Save to Tracks; export 24-bit WAV with recordist credits.

### Audio quality

Playback is rendered offline in Dart (`app/lib/audio/renderer.dart`), then played by SoLoud
(`flutter_soloud`) at 48 kHz with no further resampling:

* every pitch shift is band-limited windowed-sinc resampling (Kaiser, 12 zero crossings, cutoff lowered
  when shifting up so nothing aliases);
* the mix is 32-bit float end to end, normalised by plain gain to -1 dBFS (no limiter, no clipping);
* loops are seamless: note tails and reverb tails wrap around to the top;
* calls are kept within two octaves down and a fifth up of their own pitch, so they stay recognisable;
* exports are 24-bit WAV with TPDF dither.

## Setup on this PC

Everything lives inside this folder; nothing is installed system-wide.

```bash
source tools/env.sh                     # puts toolchain/flutter, JDK 17 and the Android SDK on PATH
.venv/bin/python tools/packbuilder/build_packs.py --region Vadodara --limit 24
tools/build_apk.sh                      # release APK with your Xeno-canto key baked in
```

Keys live in the git-ignored `.env` (`XC_API_KEY`, `EBIRD_API_KEY`). The app only receives `XC_API_KEY`,
for live search.

## Credits and licences

Bird recordings: [xeno-canto.org](https://xeno-canto.org), each under its recordist's Creative Commons
licence (listed per call in the app and in exports). Photos: iNaturalist contributors (credit shown in
the app). Species lists: eBird. ND-licensed recordings are excluded because remixing is the point.

## Instruments in the bird's intonation

Every call is also stored as an intonation contour (pitch in cents around the call's root and loudness,
every 5 ms, from pYIN). In Sketch, Studio or Bird detail, choose **Played by**: the bird as is, or violin,
strings, cello, flute, clarinet, French horn, piano, harp or marimba. The instrument plays each note with the
call's own glides and swells: the pitch contour bends the note (band-limited, time-varying sinc resampling of
the instrument sample nearest the note), and for bowed and blown instruments the call's loudness shapes the
swell. A call longer than its note is played faster (down to a quarter) so its shape survives.

Instrument samples: [VSCO 2 Community Edition](https://github.com/sgossner/VSCO-2-CE) (CC0), built by
`tools/packbuilder/build_instruments.py` (pitch of every sample measured, so tuning is exact).

Every call is also a standalone MIDI file in `midi/<species>/` (one note, pitch bend range 24 semitones,
CC11 expression). The app shares the same per call (Bird detail, piano icon) and exports whole pieces as MIDI
with one track per bird.

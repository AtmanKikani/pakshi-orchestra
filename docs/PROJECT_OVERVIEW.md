# Project overview (plain language)

## The idea

Birdsong is already music: it has melody, rhythm, glides and ornaments, much like the meend and gamak of
Indian classical music. Pakshi Orchestra ("pakshi" = bird) lets bird lovers turn the birds they heard on a
walk into a piece of music they can play with, edit and share.

It is **free and non-commercial**, made for bird enthusiasts and curious listeners, not as a product to sell.
It is built for Android first; iPhone later. The starting region is **Vadodara, Gujarat**: the app ships
with 41 local birds.

## What the user does in the app

1. **Walk** (pick birds). Choose 4 to 8 birds you heard. Each bird is shown with a small round photo. The app
   suggests a part for each one, based on how its call sounds (a sharp chirp suits percussion, a long fluting
   call suits the lead, a low call suits bass), but **any bird can play any part**. Suggestions never lock you in.
2. **Sketch.** Choose a genre preset: Lo-fi, Ambient, Raga, House, Jazz, Folk, Cinematic or Glitch. A preset
   sets the tempo, scale (or raga), rhythm feel and effects. The app makes a short loop where each bird plays its
   part. A **Tuned / Raw** switch decides whether calls are snapped to the scale or left as the bird sang them.
3. **Played by.** For each bird you choose who plays its line: the bird itself, or an instrument (violin,
   strings, cello, flute, clarinet, French horn, piano, harp, marimba, plus percussion such as bongos, timpani,
   xylophone). The instrument plays **with the bird's own intonation**: its pitch glides and swells are
   copied onto the instrument. This is the heart of the project: a violin "singing" like a koel.
4. **Extend.** Grow the sketch into a full piece of 30 seconds to 3 minutes. Today this is done either by a
   rule-based "Arranger" (fixed song shapes) or by a small on-device **AI composer**. This is the part being
   redesigned (see [ROADMAP.md](ROADMAP.md)).
5. **Studio.** One lane per bird, like a simple music workstation (DAW): mute, volume, pan, swap the call, edit
   notes bar by bar, see the original recording and who recorded it.
6. **Save and export.** Save to Tracks. Export a high-quality 24-bit WAV (with credits to the bird recordists)
   or MIDI (one track per bird) to open in other music software.
7. **Library.** Browse the built-in birds, or search Xeno-canto (a world archive of bird recordings) live.
   Users can also bring their own recordings (identified with an app like Merlin or BirdNET), which stay on
   their phone.

## Where the bird sounds come from

- **Xeno-canto** (xeno-canto.org): a free, community archive of bird recordings, each under a Creative Commons
  licence chosen by the recordist. Because the app is free and non-commercial, "non-commercial" (NC) licences
  are fine. "No derivatives" (ND) recordings are excluded, because remixing is the whole point.
- **eBird** (by the Cornell Lab): used for "which birds are actually seen around Vadodara, and how often", and
  for correct bird names.
- **iNaturalist**: bird photos, always shown with credit.

A script on the computer (the "pack builder") downloads the best recordings, cleans them up, cuts them into
individual calls, measures each call's pitch and character, and saves them into the app as high-quality WAV
files plus small MIDI files.

## Glossary

| Term | Meaning |
|---|---|
| **APK** | The Android app file. Installing an APK = installing the app outside the Play Store. |
| **Release** | A numbered version of the app (0.1.0, 0.4.0...) published on GitHub with its APK attached. |
| **Repository (repo)** | The project's folder of code and docs, stored on GitHub, with full history. |
| **Commit / push / pull** | Save a snapshot of changes / upload it to GitHub / download others' changes. |
| **Flutter** | The toolkit the app is written in (language: Dart). One codebase can later make the iPhone app too. |
| **MIDI** | Notes as data, not sound: which pitch, when, how long, how loud. Like sheet music a computer can play. |
| **Motif** | A short melodic idea; here, the bird call's phrase written as MIDI notes. |
| **Intonation contour** | The exact pitch curve and loudness of a call over time, captured every 5 ms. Used to make instruments glide like the bird. |
| **Prior** | What the AI starts from and leans towards. "Birds as a prior" = the AI develops the birds' motifs and colours, but may add other instruments and ideas. |
| **Genre preset** | Tempo, scale/raga, rhythm and effects bundled under a name such as "Lo-fi". |
| **Sampler** | Plays a recorded sound (a bird call or an instrument note) at any pitch. |
| **Resampling / pitch shift** | Changing a sound's speed or pitch digitally. Done carefully here so it doesn't sound metallic or harsh. |
| **On-device model** | An AI that runs on the phone itself, offline, with no server. |
| **Text-to-MIDI / text-to-music** | AI you describe music to in words ("dreamy lo-fi, koel leads") and it writes notes (MIDI) or audio. |
| **API key** | A personal password that lets a program use an online service (Xeno-canto, eBird). Must never be published. |
| **Colab / Kaggle** | Free websites where you can run code on a powerful Google/Kaggle graphics card (GPU) from a browser. |
| **GPU** | Graphics card. AI models run much faster on an NVIDIA GPU. Your Dell doesn't have one, which is why Colab helps. |

## The people and the history

The project ran from 19 to 21 December 2026 with Atman directing and Claude agents doing research, design and
building on Atman's PC. In that time: bird data sources were researched and chosen, a 7-screen concept design and
an architecture were drawn up, and 8 releases of the Android app were built (0.1.0 to 0.4.1). See
[CURRENT_STATE.md](CURRENT_STATE.md) for exactly what exists.

Design artefacts made along the way (Claude artifacts owned by Atman; ask him to share them if you can't open
them): concept UI screens, the architecture draft, and the bird-database research.

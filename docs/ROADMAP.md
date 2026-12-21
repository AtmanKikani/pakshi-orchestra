# Roadmap: the plan going forward

The owner (`NNAi04`) decides priorities; this is the plan as handed over. Each phase ends with something you can
**listen to or install**, so decisions are made by ear.

## Phase 0: Get set up (first session)

- Install Claude Code, Git and the GitHub CLI on the Dell; accept the repo invitation; clone the repo.
- Put the API keys Atman sends into `.env` (see [API_KEYS.md](API_KEYS.md)).
- Set up WSL (Ubuntu) and the build toolchain inside the project folder (see [SETUP_DELL.md](SETUP_DELL.md)),
  watching disk space: about 19 GB free.
- Install the current app (0.4.1) on your own Android phone and play with it for 20 minutes, so you know what
  "rigid" sounds like before we change it.

## Phase 1: Finish the listening bake-off (decide the new engine)

Atman's direction (20 Dec): *"remove the rule-based templates completely, they are awkward and rigid... I want
the AI to use the bird sounds as a prior, not the ONLY available sounds, with some flexibility to inform the
priors with instruments for the bird sounds... perhaps this will require a larger text-to-music style model,
perhaps not. The pipeline needs to be rethought."*

Make short (about 30 s) samples from the same 4 test birds (koel, bulbul, coucal, barbet) in 2 or 3 genres for
each option, rendered with the app's own sound engine where possible, and compare by ear.

| | Option 1: small on-device model | Option 2: MIDI-LLM (text-to-MIDI) | Option 3: MusicGen-melody (audio) |
|---|---|---|---|
| What it is | SkyTNT midi-model (0.2B), already in 0.4.0, freed from the templates | Llama 3.2 1B trained to write MIDI from text ([repo](https://github.com/slSeanWU/MIDI-LLM), [paper](https://arxiv.org/abs/2511.03942)), primed with bird motifs | Meta's audio model: hum it a melody (the bird call) plus a text style, get finished audio |
| Text prompt ("dreamy lo-fi, koel leads") | No (genre preset only) | **Yes** | Yes |
| Output | Notes, fully editable | Notes, fully editable | Audio only, not editable |
| Uses the app's real bird and instrument sounds | Yes | Yes | No (generates its own sound) |
| Runs on the phone, offline | **Yes** (today) | Maybe later (1B quantized via llama.cpp, a real build job) | No |
| Where to test it | Dell CPU (fine) | **Free Colab/Kaggle GPU** (fast) or Dell CPU via GGUF (a few minutes per clip, estimated) | Free Colab/Kaggle GPU |
| Licence | Apache 2.0 | Check model card (Llama 3.2 community licence) | Weights non-commercial (OK for a free app, but limiting) |
| Status | Samples exist | Not run yet | Not run yet |

**Recommended next step:** a Colab notebook in `tools/notebooks/` that runs MIDI-LLM (and, second, MusicGen-melody)
on the 4 test birds' motifs from `midi/`, returning MIDI plus an MP3 preview. Then render the MIDI with the app's
engine on the Dell for a fair comparison with Option 1. Open question to test: priming MIDI-LLM with the bird
motif as the opening notes isn't documented by its authors; the notebook should check that it works.

The likely outcome (to be confirmed by ear): notes-based generation (Option 1 or 2) stays at the core because it
keeps everything editable and uses the real bird sounds; Option 1 remains the offline fallback either way.

## Phase 2: Rebuild Extend around the winner

- **Delete the rule templates** (`RuleExtender`, the fixed section shapes in `arranger.dart`) and stop feeding
  them to the AI.
- New flow: bird motifs + genre preset (+ text prompt, if Option 2 wins) go to the model; the model writes all
  parts, including new instruments not tied to a bird; the user can still assign any bird or instrument to any
  part afterwards in Studio.
- Keep the instrument-in-the-bird's-intonation feature and the Raw-sample mode.
- Release as 0.5.0 with a keyless public build.

## Phase 3: Fix installs and make releases solid

- Close the OnePlus 12 install bug (first ask whether 0.3.1 installs; then check 16 KB page alignment, signing
  schemes, `extractNativeLibs`).
- Create a proper release signing key, keep it out of git, and back it up with the owner. (Note: APKs signed with
  the new key won't install over Atman's debug-signed builds; testers will need to uninstall once.)
- Shrink the download (split per-ABI APKs, or download the AI model on first use).

## Phase 4: Grow

- More regions beyond Vadodara (the pack builder already takes `--region`).
- Users' own recordings (shared in from Merlin/BirdNET, labelled by the user, stored only on the phone).
- Region search in the Library.
- iPhone version (Flutter makes this mostly a build/test job; needs a Mac or a cloud Mac to build).
- Possibly the Play Store (needs a one-time $25 developer account; keep the app free and non-commercial so the
  NC licences stay valid).

## Ideas parked

- Cloud audio generation with Google Magenta/Lyria: the Lyria RealTime API was shut down on 15 Dec 2026 and
  Lyria 3.5 takes no audio input, so there is no hosted way to extend a bird recording.

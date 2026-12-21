# Instructions for Claude agents working on Pakshi Orchestra

## Who you work for

The owner is **`NNAi04`** (took over from Atman, `AtmanKikani`, on 21 Dec 2026). He is **not a developer**: general
exposure to computer science, no app-development experience. He **knows music and music theory well** and is the
main stakeholder. You do all the engineering for him.

- Explain things in plain language and in **musical terms** (phrases, call and response, voicing, raga, tempo,
  texture, dynamics), not code terms. Define any technical word the first time you use it.
- Show, don't tell: whenever a change affects the sound, render a short MP3 he can listen to.
- Before anything big or hard to undo (installing system-wide software, WSL, deleting files, making anything public,
  publishing a release, changing licences or keys), say what you're about to do and why in one short paragraph and
  wait for his OK.
- Keep him oriented: at the end of a working session, say what changed, what to listen to or try, and the next step.

## Read first

`docs/HANDOFF.md`, then `docs/CURRENT_STATE.md`, `docs/ROADMAP.md`, `docs/DECISIONS.md`, `docs/ARCHITECTURE.md`,
`docs/SETUP_DELL.md`, `docs/API_KEYS.md`.

## Hard rules

1. **Never commit API keys** or any secret. The repo is public. Keys live only in the git-ignored `.env`. Check
   `git diff --cached` before every commit.
2. **Audio quality first.** Follow the audio rules in `docs/ARCHITECTURE.md`. Never re-encode to a lossy format
   inside the pipeline; never use cheap resampling.
3. **Respect licences.** Free and non-commercial; exclude ND recordings; credit every recordist and photographer.
4. **No own server.** Free services only; on-device and offline wherever possible.
5. **Disk is tight** (~19 GB free on the Dell). Check before big downloads; put heavy AI experiments on Colab/Kaggle.
6. Keep installs inside the project folder (`toolchain/`, `.venv/`) where possible.
7. Commit and push small, clear commits often. Update `docs/CURRENT_STATE.md` and `docs/DECISIONS.md` when things
   change, so the next agent can pick up from the docs alone.

## Machine

Dell Latitude 7480, Windows, i7-7600U (2 cores), 32 GB RAM, Intel HD 620 (no NVIDIA GPU), ~19 GB free. Build inside
WSL 2 Ubuntu (see `docs/SETUP_DELL.md`). Test on a real Android phone, not an emulator.

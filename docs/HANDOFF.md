# Handoff note: welcome to Pakshi Orchestra

*Written 21 December 2026, when Atman handed the project to its new owner (GitHub: `NNAi04`).*

## In one paragraph

Pakshi Orchestra is a free Android app (iPhone later) that turns real bird calls into music. You pick
birds you heard, each bird gets a musical part (lead, bass, pad, drums and so on), the app builds a short
sketch in a genre such as Lo-fi, Raga or Ambient, and then grows it into a full piece. Every sound is
either a real bird call or a real instrument (violin, piano, strings...) playing the bird's own melody and
glides. There is a working app today (version 0.4.x) that you can install on a phone. The next big job is
to **rethink how the music gets generated**, because the current approach sounds rigid.

## Who does what now

| Role | Who |
|---|---|
| Owner, main decision maker, the musical ear | You (`NNAi04`) |
| Builder | Your Claude agent (Claude Code), working on your Dell laptop |
| Previous owner, source of API keys and history | Atman (`AtmanKikani`), still the repository owner on GitHub |

You do not need to write code. Your job is to say what the music should feel like, listen to what the
agent produces, and decide. The agent's job is to do the engineering and explain it in plain, musical
language. If something it says doesn't make sense, ask it to explain again; that is expected.

## What you have been given

1. **Push access** to `github.com/AtmanKikani/pakshi-orchestra`. Accept the invitation email from GitHub
   (or open https://github.com/AtmanKikani/pakshi-orchestra/invitations while signed in as `NNAi04`).
2. **These docs.** Read them in this order:
   1. [PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md): what the app is and how it works, with a glossary.
   2. [CURRENT_STATE.md](CURRENT_STATE.md): what's built, what's released, what's broken.
   3. [ROADMAP.md](ROADMAP.md): the plan from here.
   4. [DECISIONS.md](DECISIONS.md): choices already made and the rules (constraints) behind them.
   5. [SETUP_DELL.md](SETUP_DELL.md): how the agent sets up your laptop (mostly for the agent).
   6. [API_KEYS.md](API_KEYS.md): the two keys the project uses and where they go.
   7. [ARCHITECTURE.md](ARCHITECTURE.md): the technical map of the code (for the agent).
3. **API keys**, sent to you personally by Atman. They are never stored in the repository, because the
   repository is public. See [API_KEYS.md](API_KEYS.md).
4. **A first prompt** for your Claude agent, which Atman will give you. Paste it into Claude Code once it is
   installed on your Dell.

## The three most important things to know

1. **The music pipeline is being redesigned.** The current "Extend" step uses fixed, rule-based song
   templates. Atman found them awkward and rigid, and decided they should be removed completely. The new
   idea: the bird calls are the *starting inspiration* (the "prior"), and an AI model writes the full
   arrangement around them, free to bring in other instruments. Three candidate AI approaches still need a
   listening comparison, and **your ear is now the judge**. See [ROADMAP.md](ROADMAP.md).
2. **Sound quality is the top priority.** Every audio conversion in this project is done carefully
   (lossless sources, high-quality resampling, no re-encoding to MP3 inside the pipeline). Keep it that way.
3. **Never put API keys in the repository.** It is public. Keys live in a file called `.env` on your laptop,
   which git is told to ignore.

## Open loose ends at handoff

- **Install bug on a OnePlus 12.** Versions 0.4.0 and 0.4.0-lite show "There was a problem parsing the
  package" on a friend's OnePlus 12; 0.1.0 installs fine; 0.3.1 was sent for testing but the result never
  came back. Details in [CURRENT_STATE.md](CURRENT_STATE.md).
- **The listening bake-off is half done.** Option 1 (small on-device model, no templates) was rendered in
  three genres. Option 2 (MIDI-LLM with a text prompt) never finished on Atman's PC. Option 3 (MusicGen
  melody) was not started.
- **Running MIDI-LLM** was being set up for a free Google Colab or Kaggle notebook, with your Dell (CPU only)
  as a slower offline fallback. Nothing has been built for it yet.
- **The AI model files are not in git** (they're large). The agent can re-download and re-shrink them; see
  [SETUP_DELL.md](SETUP_DELL.md). Atman can also send his copies.
- **Atman's PC-only toolchain.** The build scripts assumed Atman's Linux PC. On your Windows laptop the agent
  should use WSL (a Linux environment inside Windows). See [SETUP_DELL.md](SETUP_DELL.md).

## How to work with your agent (tips)

- Talk about the music, not the code: "the bass feels busy in the chorus", "I want the koel to answer the
  flute", "this should feel like a slow alaap before the beat comes in". The agent will translate.
- Ask for **audio you can listen to** (MP3 previews) whenever a change affects the sound.
- Ask the agent to **explain any decision in one paragraph** before it does something big or irreversible
  (deleting things, making something public, changing the release).
- The agent should commit its work to GitHub often, with a short note of what changed, so nothing is lost.
- If you're unsure what to do next, ask: "Read docs/ROADMAP.md and tell me the next step and why."

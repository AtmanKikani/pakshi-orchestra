# Setting up the Dell laptop

*Mostly for the Claude agent. The owner only needs the first section.*

Machine: Dell Latitude 7480, Windows, Intel i7-7600U (2 cores / 4 threads), 32 GB RAM, Intel HD 620 graphics
(no NVIDIA GPU, so no CUDA), about **19 GB free disk**.

## Part 1: what the owner does (about 20 minutes)

1. **Accept the GitHub invitation** as `NNAi04` (email from GitHub, or
   https://github.com/AtmanKikani/pakshi-orchestra/invitations).
2. **Install Git for Windows**: https://git-scm.com/download/win (all defaults are fine).
3. **Install Claude Code** (the Claude desktop app's Code tab, or the command-line version) following
   https://docs.claude.com/en/docs/claude-code and sign in with your Claude account.
4. **Make a project folder**, for example `C:\Users\<you>\pakshi-orchestra`, and open Claude Code in it.
5. Paste the **first prompt** Atman gave you. The agent does the rest and will ask you before anything big.
6. When Atman sends the API keys, give them to the agent **in the chat or by pasting into the `.env` file it
   creates**. Never paste them into GitHub, issues or commits.

## Part 2: what the agent does

### Principles

- **Ask before** installing anything system-wide, deleting files, changing Windows settings, making anything public,
  or publishing a release. Explain each in one plain sentence.
- **Keep installs inside the project folder** where possible (same rule as on Atman's PC: `toolchain/`, `.venv/`).
- **Watch disk space**: check free space before each large download and tell the owner if it would drop below 5 GB.

### Recommended layout: WSL 2 (Ubuntu)

The repo's scripts (`tools/*.sh`, `tools/env.sh`) are bash and were written for Linux. The smoothest path is
**WSL 2 with Ubuntu**, cloning the repo inside the Linux filesystem (e.g. `~/pakshi-orchestra`, not `/mnt/c/...`,
which is very slow). WSL install needs admin rights and a reboot: get the owner's OK and walk them through
`wsl --install -d Ubuntu` in an administrator PowerShell. Check first that virtualisation is enabled (Task Manager →
Performance → CPU → "Virtualization: Enabled").

Alternative if WSL isn't possible: native Windows Flutter + Android SDK, and port the few shell scripts to PowerShell.

### Disk budget (approximate)

| Item | Size |
|---|---|
| WSL Ubuntu base | ~2 GB |
| Repo checkout (with bird packs and instruments) | ~0.2 GB |
| Flutter SDK | ~2.5 GB |
| Android SDK (platform-tools, build-tools, one platform, NDK) | ~4 to 5 GB |
| JDK 17 | ~0.3 GB |
| Gradle and pub caches after a first build | ~2 to 3 GB |
| Python venv (numpy, scipy, librosa, soxr, onnxruntime, basic-pitch...) | ~1.5 GB |
| SkyTNT model (fp32 download ~1 GB, int8 ~0.24 GB) | ~1.3 GB |
| **Total** | **~14 to 16 GB** |

That fits in 19 GB but is tight. Skip the Android emulator (no hardware acceleration worth using on this GPU and it
costs several GB); **test on a real phone** instead, over USB (`adb`) or by sending the APK. Skip MIDI-LLM / MusicGen
weights locally at first: run them on Colab/Kaggle.

### Steps

1. Install GitHub CLI and authenticate as `NNAi04` (`gh auth login`), then
   `git clone https://github.com/AtmanKikani/pakshi-orchestra`.
2. Create `.env` from `.env.example` and fill in the keys (see [API_KEYS.md](API_KEYS.md)).
3. Toolchain into `toolchain/` (git-ignored), matching `tools/env.sh`: `toolchain/flutter` (stable channel; the app
   needs Dart SDK ^3.14), `toolchain/jdk` (Temurin 17), `toolchain/android-sdk` (cmdline-tools, platform-tools,
   build-tools, the platform and NDK version Flutter asks for). Then `source tools/env.sh && flutter doctor`.
4. Python venv: `python3 -m venv .venv` and install `numpy scipy soundfile soxr librosa requests python-dotenv mido
   onnxruntime basic-pitch`. Pin what works in a new `tools/requirements.txt` and commit it (it doesn't exist yet).
5. AI model (for the current on-device composer):
   - Download `config.json`, `onnx/model_base.onnx`, `onnx/model_token.onnx` from
     https://huggingface.co/skytnt/midi-model-tv2o-medium into `tools/model/weights/`. (`tools/model/fetch.sh` does
     this but has Atman's path hard-coded: fix it to use a path relative to the script.)
   - Get `MIDI.py` and `midi_tokenizer.py` from https://github.com/SkyTNT/midi-model into `tools/model/src/`.
   - Make the int8 versions `model_base.int8.onnx` and `model_token.int8.onnx` (ONNX Runtime dynamic quantisation,
     `onnxruntime.quantization.quantize_dynamic`, weight type QInt8). This step was done by hand on Atman's PC; turn
     it into a script (`tools/model/quantize.py`) and check the outputs are ~207 MB and ~30 MB and that
     `spike.py --int8` still continues a sketch in key. Or ask Atman to send his two int8 files.
6. Run the checks: `dart run tools/check/render_check.dart` (and the other files in `tools/check/`).
7. Build: `tools/build_apk.sh` (full), `LITE=1 tools/build_apk.sh` (no AI), `PUBLIC=1 tools/build_apk.sh` (no keys).
   A first Gradle build on this 2-core CPU can take 15 to 30 minutes; later builds are faster.
8. `tools/release.sh` reads a token from `~/.git-credentials`. On the Dell, prefer `gh release create` /
   `gh release upload` with the owner's `gh` login, and update the script. Releases go to the AtmanKikani repo, which
   needs only push access.

### MIDI-LLM / MusicGen on free GPUs

- **Google Colab** (free T4 GPU, 15 GB): sessions up to about 12 hours; needs a Google account.
  **Kaggle** (free, about 30 GPU hours a week): needs a phone-verified account.
- MIDI-LLM 1B (`slseanwu/MIDI-LLM_Llama-3.2-1B`, ~1.5B parameters, ~3 GB in half precision) fits easily on a T4.
  About 2,000 tokens per 30-second clip.
- Put notebooks in `tools/notebooks/`, with an "Open in Colab" link in a README, so the owner can run them by clicking
  "Run all". The notebook should read motifs from this repo's `midi/` folder (it's public, so it can `git clone`), take
  a text prompt, and output MIDI plus an MP3 preview.
- CPU fallback on the Dell: a quantised GGUF build (e.g. `rhymeswithlion/MIDI-LLM_Llama-3.2-1B-Q4_K_M-GGUF`) with
  llama.cpp, about 1 GB on disk; expect minutes per clip (estimate, not measured). Note MIDI-LLM extends the Llama
  vocabulary with MIDI tokens, so verify that the GGUF's tokenizer round-trips them before relying on it.

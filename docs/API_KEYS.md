# API keys

The project uses two free API keys. **They are never committed to this repository** (it is public). Atman will send
his keys to the new owner personally; the owner may also make their own (both are free).

| Key | Service | Used by | Needed for |
|---|---|---|---|
| `XC_API_KEY` | Xeno-canto API v3 (bird recordings) | the pack builder, and the app (live search in the Library) | Building bird packs; live search in non-public builds |
| `EBIRD_API_KEY` | eBird API 2.0 (species lists, sightings) | the pack builder only | Building bird packs for a region |

Get your own: Xeno-canto: create an account at xeno-canto.org and find the key on your account page.
eBird: sign in at ebird.org and request a key at https://ebird.org/api/keygen.

## Where they go

In a file called `.env` at the top of the repository folder (next to `README.md`), one per line:

```
XC_API_KEY=paste-xeno-canto-key-here
EBIRD_API_KEY=paste-ebird-key-here
```

`.env` is listed in `.gitignore`, so git will not upload it. Copy `.env.example` to `.env` to start.

- `tools/packbuilder/build_packs.py` reads both keys from `.env`.
- `tools/build_apk.sh` passes **only** `XC_API_KEY` (and optionally `MODEL_URL`) into the app at build time.
  `PUBLIC=1 tools/build_apk.sh` builds with no keys at all.

## Rules

- Never paste a key into code, a commit, an issue, a pull request, a notebook that gets committed, or a release note.
- Before every commit, the agent checks `git diff --cached` for anything that looks like a key.
- An APK built with `XC_API_KEY` contains that key, and anyone with the APK can extract it. Atman accepted this risk for
  his own key in 0.4.0. Prefer `PUBLIC=1` builds for anything shared widely, or use the owner's own key.
- Colab/Kaggle notebooks should ask for keys at run time (Colab "Secrets" / Kaggle "Secrets"), never store them in the notebook.
- If a key leaks, regenerate it on the service's website and update `.env`.

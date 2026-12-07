# Dew (explore branch)

Personal lifestyle shell growing out of Calorie Tracker. **Do not merge to `main` until a deliberate cutover.**

## Display name

Home-screen name is **Dew**. Bundle ID / App Group / CloudKit container stay `ewew.design.Calorie-Tracker` on this branch.

## Tagalog cloud AI

Corrections use **OpenAI** `gpt-4o-mini` (`https://api.openai.com/v1/chat/completions`).

Provide a key either:

1. **Settings → Tagalog → OpenAI API key** (stored in Keychain), or
2. Xcode scheme env: `DEW_OPENAI_API_KEY` or `OPENAI_API_KEY`

Kill switch: **Settings → Cloud AI corrections** (default on). Offline / kill-switch / missing key → practice + self-rate still complete Tagalog routines.

## Modules in this cut

- Day rail: Calories · Routines · Tagalog · Journal
- User-created routines (manual + Tagalog practice + **Timer** kinds; empty by default)
- Timer routines: duration (default 15 min), dedicated countdown page, wall-clock session + local notification so leaving the page / backgrounding still finishes; marks the day done
- Gratitude journal (1–3 lines, optional evening reminder)
- Tagalog practice loop with CEFR snapshot + linked routine completion
- Unified Settings (calories goals + module prefs + privacy copy)

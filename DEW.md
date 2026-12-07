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

## Day surface (home)

Home is one day: calorie ring + food first, then any routines for that day as start/complete cards, then gratitude. No module tab rail.

Global **+** adds food, speak-food, a new routine, Tagalog practice, or gratitude.

## Also in this cut

- User-created routines (manual + Tagalog practice + **Timer**; empty by default)
- Timer routines: duration (default 15 min), countdown page, wall-clock + notification; marks the day done
- **Gratitude:** one strong prompt + spacious free-write (Change prompt); multiple notes/day as a quiet timeline — not a 1/2/3 form
- Tagalog practice with CEFR snapshot + linked routine completion
- Unified Settings

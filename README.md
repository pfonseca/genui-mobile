# GenUI Mobile

**Every screen in this app is composed by an agent from a locked catalog.** What's hand-written is the shell — an input bar, an error state, and the widget registry — plus the code that computes the numbers.

[![CI](https://github.com/pfonseca/genui-mobile/actions/workflows/ci.yml/badge.svg)](https://github.com/pfonseca/genui-mobile/actions/workflows/ci.yml)

<p align="center">
  <img src="docs/screenshots/01-overview.png" width="270" alt="Session overview composed by the agent">
  <img src="docs/screenshots/02-pace.png" width="270" alt="Race pace screen, different shape, same catalog">
  <img src="docs/screenshots/03-strategy.png" width="270" alt="Strategy screen composed for a different question">
</p>

The data is an unofficial F1 session (OpenF1), committed as a 154 KB fixture, so
the app runs with no network. The interesting part is not the racing — it's the
seam: **the agent picks the panels, the app computes every number.**

```jsonc
// what the agent returns
{"title": "Race pace",
 "panels": [
   {"component": "StatTile",  "props": {"label": "Mean of paces", "value": "Top 4"}},
   {"component": "PaceChart", "props": {"drivers": "81,3,12,1", "fromLap": 2, "toLap": 58}}
 ]}
```

No lap time appears in that document. `PaceChart` resolves those driver numbers
against the fixture and draws what it finds — so a model that hallucinates
`1:23.4` has nowhere to put it. That is the one rule the whole design hangs on.

## The model slot is an interface, not an assumption

`GenAgent` has three implementations, chosen at build time, and a fourth you'd
add for release:

| Implementation | Key | Used by | Notes |
| --- | --- | --- | --- |
| `RecordedAgent` | none | **default, tests, CI, screenshots** | replays a committed model response |
| `LiveGeminiAgent` | `--dart-define=GEMINI_API_KEY=…` | local experiments | **dev only** — a key in a binary is a leaked key |
| `ServerAgent` | `--dart-define=SERVER=…` | your backend | posts to a Genkit server that holds the key |
| *Firebase AI Logic* | none in the app | **recommended for shipping** | Google holds the key, App Check ties calls to your app |

```bash
cd app
fvm install
fvm flutter pub get
fvm flutter run                                   # recorded model, no key
fvm flutter run --dart-define=GEMINI_API_KEY=...  # live Gemini, dev only
```

Why the default is a recording: a fully generated interface is otherwise
untestable and every screenshot is a different layout. Here the model chooses
once, that choice is committed, and CI replays it. **Record with a key, replay
without one.**

```bash
GEMINI_API_KEY=... scripts/record.sh pace "Who had the best race pace?"
```

`scripts/record.sh` asks the model the question, validates the JSON, and writes
`app/assets/records/<name>.json`. Re-record when the prompt or the catalog
changes — the diff in that file *is* the change in the interface.

## The trust boundary

Everything a model returns goes through `validateAnswer` before it reaches a
widget: unknown components dropped, non-map props replaced with `{}`, junk
answers degraded to an empty screen instead of an exception. The page then keeps
the previous surface on screen when a turn fails — a stale screen beats a blank
one.

Non-negotiable if you ship this: the catalog is an allow-list. The model can
only place components you registered, and every action comes back into Dart
where the app decides what it is allowed to do. A generative UI that can render
arbitrary widgets is a remote-code path with nicer output.

## Layout

```
app/lib/
  agent/agent.dart            GenAgent interface, system prompt, session summary
  agent/implementations.dart  recorded + live Gemini + server, and the validator
  agent/answer.dart           the Answer model and the A2UI v1.0 message builder
  surface/catalog.dart        the catalog: 9 selector-driven components
  panels.dart                 the widgets (pace delta chart, stint ribbon, track map…)
  analysis.dart               gap arithmetic, median pace, undercut pricing
  page.dart                   the shell: input, error state, surface
scripts/record.sh             record a model response into assets/records/
scripts/                      (fixture fetch lives in the sibling race-lab repo)
```

## Tests — 13, all keyless

`fvm flutter test`:

- **nesting survives**: `Card` around a panel, `Row` of two tiles, single-child
  `child:` refs intact end to end
- unknown components, bad ids and duplicates never reach the frame
- props outside a component's allow-list are stripped — no `color`, no
  `fontSize`, no `catalogId` of the model's choosing
- a cycle, a dangling child and a second-parent reference are cut from the
  parent list instead of throwing
- no root, or a tree deeper than 8 levels, produces no screen rather than a
  broken one
- an unknown driver number drops the panel; unknown numbers inside a known list
  are trimmed; lap numbers are clamped to the race; a non-numeric lap drops the
  panel
- every plan mints a new surface id
- every recording plans into a renderable screen with **nothing dropped**, and
  the undercut recording is genuinely nested

## What this is not

- **Not a live app yet.** The recorded path is the default; the live path is
  implemented and wired but needs your key or Firebase project to run.
- **Not streaming.** One model call per screen, no partial surfaces.
- **No persistence.** Reload and you're back to the overview.
- **One race.** Swap the fixture to change it.

MIT. Session data from [OpenF1](https://openf1.org); circuit geometry from
[MultiViewer](https://multiviewer.app). Unofficial, not affiliated with Formula 1.

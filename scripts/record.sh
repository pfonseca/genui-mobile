#!/usr/bin/env bash
# Record a model response into app/assets/records/<name>.json.
#
#   GEMINI_API_KEY=... scripts/record.sh pace "Who had the best race pace?"
#
# Why: the app ships a recorded model so tests, CI and screenshots need no key
# and never change. This is how those recordings are made (and re-made when the
# prompt or catalog changes) — record with your key, replay without it.
set -euo pipefail

name="${1:?usage: record.sh <record-name> \"<question>\"}"
question="${2:?usage: record.sh <record-name> \"<question>\"}"
: "${GEMINI_API_KEY:?set GEMINI_API_KEY (AI Studio free tier is enough)}"
model="${MODEL:-gemini-flash-latest}"
out="app/assets/records/${name}.json"
summary="$(python3 - <<'PY'
import json
d = json.load(open('app/assets/fixtures/session.json'))
print(json.dumps({
    "race": d["meta"]["race"],
    "circuit": d["meta"]["circuit"],
    "date": d["meta"]["date"],
    "laps": d["result"][0]["laps"] if d["result"] else 0,
    "drivers": [{"n": x["n"], "code": x["code"], "team": x["team"]} for x in d["drivers"]],
    "standings": [{"pos": r["pos"], "code": next(x["code"] for x in d["drivers"] if x["n"] == r["d"])} for r in d["result"][:10]],
}))
PY
)"

prompt="$(cat <<EOF
You are the interface for an unofficial Formula 1 race explorer. For the user's
question, decide which panels answer it, then answer with ONE JSON object, no
markdown fence:

{"title": "<short>", "subtitle": "<one line>", "badge": "<chip>",
 "panels": [{"component": "<name>", "props": {}}],
 "trace": ["why this panel, in a few words"]}

Allowed components and their props (all props are SELECTORS, never values):
- StatTile    {label, value, sub}          value is a label like "Top 5", never a time
- VerdictCard {title, body, worked(bool)}
- PaceChart   {drivers: "1,4,16", fromLap, toLap}
- GapChart    {lap}
- StintRibbon {drivers: "1,4,16"}
- TrackMap    {showCorners(bool)}
- WeatherStrip {}
- StandingsList {limit}

Hard rules:
- Never output a lap time, gap or temperature. The app computes those from the
  selectors. Any number you invent is wrong on screen.
- At most 5 panels, best first.
- drivers must be numbers that appear in the session summary you were given.

Session: ${summary}

Question: ${question}
EOF
)"

payload="$(python3 - "$prompt" <<'PY'
import json, sys
print(json.dumps({
    "contents": [{"role": "user", "parts": [{"text": sys.argv[1]}]}],
    "generationConfig": {"temperature": 0.2, "responseMimeType": "application/json"},
}))
PY
)"

raw="$(curl -sS -X POST \
  "https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${GEMINI_API_KEY}" \
  -H 'content-type: application/json' \
  -d "$payload")"

python3 - "$raw" "$out" <<'PY'
import json, pathlib, sys
raw, out = sys.argv[1], sys.argv[2]
try:
    body = json.loads(raw)
except json.JSONDecodeError:
    sys.exit(f"not JSON from the API: {raw[:300]}")
if 'candidates' not in body:
    sys.exit(f"API error: {json.dumps(body)[:400]}")
text = ''.join(p.get('text', '') for p in body['candidates'][0]['content']['parts'])
start, end = text.find('{'), text.rfind('}')
if start == -1 or end <= start:
    sys.exit(f"model did not answer with JSON: {text[:300]}")
answer = json.loads(text[start:end + 1])
pathlib.Path(out).write_text(json.dumps(answer, indent=2) + "\n")
print(f"wrote {out}: {len(answer.get('panels', []))} panels, title={answer.get('title')!r}")
PY

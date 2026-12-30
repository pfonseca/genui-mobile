import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../session.dart';
import 'answer.dart';

/// The model slot.
///
/// Three implementations ship here and they are interchangeable at runtime:
///
/// * [RecordedAgent]  — replays a committed model response. No key, no network.
///   This is what the tests, CI and the screenshots use.
/// * [LiveGeminiAgent] — calls Gemini directly with a key passed at build time.
///   Developer-only: a key in a shipped binary is a leaked key.
/// * [ServerAgent]     — posts to a Genkit server that holds the key.
///
/// A shipping build should use Firebase AI Logic (Google holds the key, App
/// Check ties calls to the app); that is a fourth implementation of this one
/// interface, not a change to anything below it.
abstract class GenAgent {
  String get name;

  /// The catalog document the model is allowed to compose from.
  String get catalogDoc;

  Future<Answer> ask(String question, Session session);
}

/// The contract every implementation feeds the model. Kept in one place so the
/// live and recorded paths cannot drift apart.
const systemPrompt = '''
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
''';

/// The session facts a model needs to choose selectors — no raw lap arrays.
String sessionSummary(Session session) => jsonEncode({
  'race': session.meta.race,
  'circuit': session.meta.circuit,
  'date': session.meta.date,
  'laps': session.result.isEmpty ? 0 : session.result.first.laps,
  'drivers': [
    for (final d in session.drivers)
      {'n': d.number, 'code': d.code, 'team': d.team},
  ],
  'standings': [
    for (final r in session.result.take(10))
      {'pos': r.position, 'code': session.driver(r.driver).code},
  ],
});

/// Strips fences and prose: models answer with what they were told not to.
String extractJson(String raw) {
  final start = raw.indexOf('{');
  final end = raw.lastIndexOf('}');
  if (start == -1 || end <= start) {
    throw const FormatException('the model did not answer with JSON');
  }
  return raw.substring(start, end + 1);
}

/// Loads a recorded response from the app bundle.
Future<Map<String, Object?>> loadRecord(String name) async =>
    jsonDecode(await rootBundle.loadString('assets/records/$name.json')) as Map<String, Object?>;

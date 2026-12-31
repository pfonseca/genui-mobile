import 'dart:convert';
import 'dart:io';

import '../session.dart';
import 'agent.dart';
import 'contract.dart';

/// Replays a committed model response. This is the model slot with the network
/// removed — what the tests, CI and the screenshots run on.
///
/// The index is literal: it maps the question that was asked when the response
/// was recorded to the file that holds the answer. A question it has never seen
/// falls back to the closest match, then to the overview — a replay cache, not
/// a language model, and it says so in `source`.
class RecordedAgent implements GenAgent {
  RecordedAgent({this.record = 'recorded'});

  final String record;

  static const _index = <String, String>{
    'who had the best race pace?': 'pace',
    'was the undercut worth it?': 'undercut',
    'show me the last 10 laps': 'closing',
    'show me the strategy': 'strategy',
    'what were the conditions?': 'conditions',
    'how did the race unfold?': 'overview',
  };

  @override
  String get name => 'recorded model';


  @override
  Future<SurfacePlan> ask(String question, Session session) async {
    final key = question.trim().toLowerCase();
    var file = _index[key];
    if (file == null) {
      // Closest known question by keyword overlap — still a replay, just a
      // forgiving one.
      var best = 0;
      for (final entry in _index.entries) {
        final score = _overlap(key, entry.key);
        if (score > best) {
          best = score;
          file = entry.value;
        }
      }
    }
    file ??= 'overview';
    final raw = await loadRecord(file);
    return planFor(raw, session, source: 'recorded·$file');
  }

  static int _overlap(String a, String b) {
    final words = a.split(RegExp(r'[^a-z0-9]+')).where((w) => w.length > 3).toSet();
    final other = b.split(RegExp(r'[^a-z0-9]+')).where((w) => w.length > 3).toSet();
    return words.intersection(other).length;
  }
}

/// Calls Gemini directly from the app with a key passed at build time:
///
///     flutter run --dart-define=GEMINI_API_KEY=...
///
/// Developer-only. A key inside a shipped binary is recoverable in under a
/// minute; for a release build, use Firebase AI Logic (same interface, Google
/// holds the key) or [ServerAgent].
class LiveGeminiAgent implements GenAgent {
  LiveGeminiAgent({required this.apiKey, this.model = 'gemini-flash-latest'});

  final String apiKey;
  final String model;

  @override
  String get name => 'gemini ($model)';


  @override
  Future<SurfacePlan> ask(String question, Session session) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
    );
    final body = jsonEncode({
      'systemInstruction': {
        'parts': [
          {'text': systemPrompt},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': 'Session: ${sessionSummary(session)}\n\nQuestion: $question'},
          ],
        },
      ],
      'generationConfig': {'temperature': 0.2, 'responseMimeType': 'application/json'},
    });

    final client = HttpClient();
    try {
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.write(body);
      final response = await request.close();
      final payload = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw FormatException('gemini ${response.statusCode}: ${payload.substring(0, payload.length.clamp(0, 200))}');
      }
      final json = jsonDecode(payload) as Map<String, Object?>;
      final candidates = json['candidates'] as List? ?? const [];
      if (candidates.isEmpty) throw const FormatException('gemini returned no candidates');
      final parts = ((candidates.first as Map)['content'] as Map?)?['parts'] as List? ?? const [];
      final text = parts.map((p) => (p as Map)['text'] ?? '').join();
      return planFor(jsonDecode(extractJson(text)) as Map<String, Object?>, session, source: 'gemini');
    } finally {
      client.close();
    }
  }
}

/// Posts to the Genkit server in `server/`, which holds the key.
class ServerAgent implements GenAgent {
  ServerAgent(this.baseUrl);

  final String baseUrl;

  @override
  String get name => 'genkit server ($baseUrl)';


  @override
  Future<SurfacePlan> ask(String question, Session session) async {
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse('$baseUrl/ask'));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'question': question, 'summary': jsonDecode(sessionSummary(session))}));
      final response = await request.close();
      final payload = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw FormatException('server ${response.statusCode}: ${payload.substring(0, payload.length.clamp(0, 200))}');
      }
      return planFor(jsonDecode(payload) as Map<String, Object?>, session, source: 'server');
    } finally {
      client.close();
    }
  }
}

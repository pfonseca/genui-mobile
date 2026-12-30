import 'package:material_ui/material_ui.dart';

import 'agent/agent.dart';
import 'agent/implementations.dart';
import 'page.dart';
import 'session.dart';
import 'theme.dart';

/// Which agent is live, in order of preference:
///
///   --dart-define=SERVER=http://host:8080   -> Genkit server holds the key
///   --dart-define=GEMINI_API_KEY=...        -> direct Gemini call (dev only)
///   (neither)                               -> recorded model, no network
///
/// A release build should use Firebase AI Logic, which is the same interface
/// with Google holding the key.
GenAgent buildAgent() {
  const server = String.fromEnvironment('SERVER');
  const key = String.fromEnvironment('GEMINI_API_KEY');
  if (server.isNotEmpty) return ServerAgent(server);
  if (key.isNotEmpty) return LiveGeminiAgent(apiKey: key);
  return RecordedAgent();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = await Session.load();
  runApp(GenUiMobileApp(session: session, agent: buildAgent()));
}

class GenUiMobileApp extends StatelessWidget {
  const GenUiMobileApp({super.key, required this.session, required this.agent});

  final Session session;
  final GenAgent agent;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'GenUI Mobile',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: GenPage(session: session, agent: agent),
  );
}

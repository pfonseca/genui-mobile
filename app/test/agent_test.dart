import 'package:a2ui_flutter/basic_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui_mobile/agent/agent.dart';
import 'package:genui_mobile/agent/answer.dart';
import 'package:genui_mobile/agent/implementations.dart';
import 'package:genui_mobile/session.dart';
import 'package:genui_mobile/surface/catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Session session;

  setUpAll(() async => session = await Session.load());

  group('the model slot', () {
    test('the recorded agent answers every suggested question', () async {
      final agent = RecordedAgent();
      const questions = [
        'How did the race unfold?',
        'Who had the best race pace?',
        'Was the undercut worth it?',
        'Show me the last 10 laps',
        'Show me the strategy',
        'What were the conditions?',
      ];
      for (final q in questions) {
        final answer = await agent.ask(q, session);
        expect(answer.panels, isNotEmpty, reason: q);
        expect(answer.title, isNotEmpty, reason: q);
        expect(answer.source, startsWith('recorded'), reason: q);
      }
    });

    test('an unknown question still gets a screen, and admits it is a replay', () async {
      final answer = await RecordedAgent().ask('did the fresh rubber pay off?', session);
      expect(answer.panels, isNotEmpty);
      expect(answer.source, contains('recorded'));
    });

    test('the recorded answers differ per question', () async {
      final agent = RecordedAgent();
      final pace = await agent.ask('who had the best race pace?', session);
      final strategy = await agent.ask('show me the strategy', session);
      expect(pace.panels.first.component, 'StatTile');
      expect(strategy.panels.first.component, 'StintRibbon');
    });
  });

  group('the validator is the trust boundary', () {
    test('unknown components and junk shapes are dropped, not thrown', () {
      final answer = validateAnswer({
        'title': 'x',
        'panels': [
          {'component': 'PaceChart', 'props': {'drivers': '81,3', 'fromLap': 2}},
          {'component': 'AnArbitraryWidget', 'props': <String, Object?>{}},
          {'component': 42},
          'not a panel',
          {'component': 'TrackMap', 'props': 'not a map'},
        ],
        'trace': ['a'],
      });

      expect(answer.panels.map((p) => p.component).toList(), ['PaceChart', 'TrackMap']);
      expect(answer.panels.last.props, isEmpty, reason: 'a broken props value becomes empty, not an exception');
    });

    test('a completely malformed answer still yields a usable Answer', () {
      final answer = validateAnswer({'panels': 'not a list'});
      expect(answer.panels, isEmpty);
      expect(answer.title, 'Race');
      expect(answer.trace, isEmpty);
    });

    test('props that survive are the ones the catalog declares', () {
      final answer = validateAnswer({
        'panels': [
          {'component': 'PaceChart', 'props': {'drivers': '81,3', 'fromLap': 2, 'toLap': 58}},
        ],
      });
      final props = answer.panels.single.props;
      expect(props['drivers'], '81,3');
      expect(props['fromLap'], 2);
    });
  });

  group('the surface the app renders', () {
    test('the spec broadcasts the catalog id the package registers', () {
      expect(AnswerSpec.basicCatalogId, basicCatalog().id);
    });

    test('every child id resolves, and every id is a valid identifier', () async {
      final answer = await RecordedAgent().ask('was the undercut worth it?', session);
      final messages = AnswerSpec.messages(answer, version: 3);
      final components = (messages.last['updateComponents'] as Map)['components'] as List;
      final ids = components.map((c) => (c as Map)['id']).toSet();

      final referenced = <String>{};
      for (final c in components) {
        final map = c as Map;
        if (map['child'] is String) referenced.add(map['child'] as String);
        if (map['children'] is List) referenced.addAll((map['children'] as List).cast<String>());
      }

      expect(ids.contains('root'), isTrue);
      expect(ids.containsAll(referenced), isTrue, reason: 'dangling: ${referenced.difference(ids)}');
      for (final id in ids) {
        expect(RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(id as String), isTrue, reason: 'bad id: $id');
      }
    });

    test('every driver selector resolves against the committed fixture', () async {
      const questions = [
        'How did the race unfold?',
        'Who had the best race pace?',
        'Was the undercut worth it?',
        'Show me the last 10 laps',
        'Show me the strategy',
        'What were the conditions?',
      ];
      for (final q in questions) {
        final answer = await RecordedAgent().ask(q, session);
        for (final panel in answer.panels) {
          final drivers = panel.props['drivers'];
          if (drivers is! String || drivers.isEmpty) continue;
          for (final part in drivers.split(',')) {
            expect(
              session.drivers.any((d) => d.number == int.parse(part)),
              isTrue,
              reason: 'unknown driver "$part" from "$q"',
            );
          }
        }
      }
    });

    test('every component the recordings use exists in the catalog', () async {
      final known = raceCatalog(session).components.keys.toSet();
      for (final name in ['pace', 'undercut', 'closing', 'strategy', 'conditions', 'overview']) {
        final answer = validateAnswer(await loadRecord(name), source: 't');
        expect(answer.panels, isNotEmpty, reason: name);
        for (final panel in answer.panels) {
          expect(known.contains(panel.component), isTrue, reason: '${panel.component} in $name');
        }
      }
    });
  });
}

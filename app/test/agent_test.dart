import 'package:flutter_test/flutter_test.dart';
import 'package:genui_mobile/agent/contract.dart';
import 'package:genui_mobile/agent/implementations.dart';
import 'package:genui_mobile/session.dart';
import 'package:genui_mobile/surface/catalog.dart';

/// The contract: a model writes a component tree, and this file is the only
/// thing between that tree and the widget layer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Session session;
  setUpAll(() async => session = await Session.load());

  Map<String, Object?> tree(List<Map<String, Object?>> components, {List<String> trace = const []}) =>
      {'components': components, 'trace': trace};

  List<Map<String, Object?>> componentsOf(SurfacePlan plan) =>
      ((plan.messages.last['updateComponents'] as Map)['components'] as List).cast<Map<String, Object?>>();

  group('the model composes the tree', () {
    test('nesting survives: Card around a panel, Row of two tiles', () {
      final plan = planFor(
        tree([
          {'id': 'root', 'component': 'Column', 'children': ['row', 'card']},
          {'id': 'row', 'component': 'Row', 'children': ['a', 'b'], 'justify': 'spaceBetween'},
          {'id': 'a', 'component': 'StatTile', 'label': 'A', 'value': '1'},
          {'id': 'b', 'component': 'StatTile', 'label': 'B', 'value': '2'},
          {'id': 'card', 'component': 'Card', 'child': 'gaps'},
          {'id': 'gaps', 'component': 'GapChart', 'lap': 58},
        ]),
        session,
      );

      expect(plan.dropped, isEmpty);
      final components = componentsOf(plan);
      expect(components.firstWhere((c) => c['id'] == 'root')['children'], ['row', 'card']);
      expect(components.firstWhere((c) => c['id'] == 'row')['children'], ['a', 'b']);
      expect(components.firstWhere((c) => c['id'] == 'row')['justify'], 'spaceBetween');
      expect(components.firstWhere((c) => c['id'] == 'card')['child'], 'gaps');
    });

    test('every emitted component is registered and carries our catalog id', () {
      final plan = planFor(_paceTree(), session);
      final known = raceCatalog(session).components.keys;
      for (final c in componentsOf(plan)) {
        expect(componentProps.containsKey(c['component']), isTrue, reason: '${c['component']}');
        if (!_basic(c['component']! as String)) {
          expect(known.contains(c['component']), isTrue, reason: '${c['component']} not in catalog');
        }
        final expected = _basic(c['component']! as String) ? basicCatalogId : raceCatalogId;
        expect(c['catalogId'], expected, reason: '${c['id']} must not choose its own catalog');
      }
    });
  });

  group('the validator is the trust boundary', () {
    test('unknown components, bad ids and duplicates are dropped', () {
      final plan = planFor(
        tree(
          [
            {'id': 'root', 'component': 'Column', 'children': ['evil', 'bad-id']},
            {'id': 'evil', 'component': 'EvilWidget'},
            {'id': 'bad-id', 'component': 'StatTile', 'label': 'x', 'value': 'y'},
          ],
        ),
        session,
      );

      expect(componentsOf(plan).map((c) => c['id']).toList(), ['root']);
      expect(plan.dropped, contains('unknown component EvilWidget'));
      expect(plan.dropped.any((d) => d.startsWith('bad id')), isTrue);
    });

    test('props outside the allow-list cannot reach the component', () {
      final plan = planFor(
        tree([
          {'id': 'root', 'component': 'Column', 'children': ['tile']},
          {
            'id': 'tile',
            'component': 'StatTile',
            'label': 'L',
            'value': 'V',
            'color': '#ff0000',
            'fontSize': 42,
            'catalogId': 'https://evil.example/catalog.json',
          },
        ]),
        session,
      );

      final tile = componentsOf(plan).firstWhere((c) => c['id'] == 'tile');
      expect(tile.containsKey('color'), isFalse, reason: 'the model cannot restyle a component');
      expect(tile.containsKey('fontSize'), isFalse);
      expect(tile['catalogId'], raceCatalogId);
    });

    test('a cycle, a missing child and a second parent are cut', () {
      final plan = planFor(
        tree([
          {'id': 'root', 'component': 'Column', 'children': ['a', 'ghost', 'a']},
          {'id': 'a', 'component': 'Column', 'children': ['root']},
        ]),
        session,
      );

      final components = componentsOf(plan);
      expect(components.map((c) => c['id']).toList(), ['root', 'a']);
      expect(components.firstWhere((c) => c['id'] == 'root')['children'], ['a']);
      expect(components.firstWhere((c) => c['id'] == 'a')['children'], isEmpty);
      expect(plan.dropped.any((d) => d.contains('cycle')), isTrue);
      expect(plan.dropped.any((d) => d.contains('missing component ghost')), isTrue);
    });

    test('no root, or too deep, produces no screen', () {
      expect(planFor(tree([{'id': 'a', 'component': 'Text', 'text': 'x'}]), session).isEmpty, isTrue);

      final deep = <Map<String, Object?>>[
        {'id': 'root', 'component': 'Column', 'children': ['c1']},
      ];
      for (var i = 1; i < 12; i++) {
        deep.add({'id': 'c$i', 'component': 'Column', 'children': ['c${i + 1}']});
      }
      deep.add({'id': 'c12', 'component': 'Text', 'text': 'bottom'});
      final plan = planFor(tree(deep), session);
      expect(plan.dropped.any((d) => d.contains('deeper than')), isTrue);
    });
  });

  group('selectors are resolved, not trusted', () {
    test('an unknown driver drops the panel instead of drawing an empty box', () {
      final plan = planFor(
        tree([
          {'id': 'root', 'component': 'Column', 'children': ['chart']},
          {'id': 'chart', 'component': 'PaceChart', 'drivers': '999,1000'},
        ]),
        session,
      );
      expect(componentsOf(plan).map((c) => c['id']), isNot(contains('chart')));
      expect(plan.dropped.any((d) => d.contains('no known drivers')), isTrue);
    });

    test('known drivers are kept, whitespace normalised, unknowns trimmed', () {
      final plan = planFor(
        tree([
          {'id': 'root', 'component': 'Column', 'children': ['chart']},
          {'id': 'chart', 'component': 'PaceChart', 'drivers': ' 3 , 81 ,999', 'fromLap': 2, 'toLap': 58},
        ]),
        session,
      );
      final chart = componentsOf(plan).firstWhere((c) => c['id'] == 'chart');
      expect(chart['drivers'], '3,81');
      expect(chart['fromLap'], 2);
    });

    test('lap numbers are clamped into the race', () {
      final plan = planFor(
        tree([
          {'id': 'root', 'component': 'Column', 'children': ['gaps']},
          {'id': 'gaps', 'component': 'GapChart', 'lap': 9999},
        ]),
        session,
      );
      expect(componentsOf(plan).firstWhere((c) => c['id'] == 'gaps')['lap'], session.result.first.laps);
    });

    test('a non-numeric lap drops the panel', () {
      final plan = planFor(
        tree([
          {'id': 'root', 'component': 'Column', 'children': ['gaps']},
          {'id': 'gaps', 'component': 'GapChart', 'lap': 'the last one'},
        ]),
        session,
      );
      expect(componentsOf(plan).map((c) => c['id']), isNot(contains('gaps')));
    });
  });

  test('every plan mints a fresh surface id', () {
    String id(SurfacePlan p) => (p.messages.first['createSurface'] as Map)['surfaceId'] as String;
    expect(id(planFor(tree([_column()]), session)), isNot(id(planFor(tree([_column()]), session))));
  });

  group('the recorded agent speaks the same contract', () {
    test('every recording plans into a renderable screen with nothing dropped', () async {
      final agent = RecordedAgent();
      for (final q in [
        'How did the race unfold?',
        'Who had the best race pace?',
        'Was the undercut worth it?',
        'Show me the last 10 laps',
        'Show me the strategy',
        'What were the conditions?',
      ]) {
        final plan = await agent.ask(q, session);
        expect(plan.isEmpty, isFalse, reason: q);
        expect(plan.dropped, isEmpty, reason: '$q dropped ${plan.dropped}');
        expect(componentsOf(plan).first['id'], 'root', reason: q);
      }
    });

    test('the undercut recording is genuinely nested', () async {
      final plan = await RecordedAgent().ask('was the undercut worth it?', session);
      final card = componentsOf(plan).firstWhere((c) => c['id'] == 'card');
      expect(card['component'], 'Card');
      expect(card['child'], 'verdict', reason: 'Card > VerdictCard, composed rather than appended');
    });
  });
}

bool _basic(String name) => const {'Text', 'Column', 'Row', 'Card', 'Divider', 'Button'}.contains(name);

Map<String, Object?> _column() => {'id': 'root', 'component': 'Column', 'children': <String>[]};

Map<String, Object?> _paceTree() => {
  'components': [
    {'id': 'root', 'component': 'Column', 'children': ['t', 'p']},
    {'id': 't', 'component': 'Text', 'text': 'Race pace'},
    {'id': 'p', 'component': 'PaceChart', 'drivers': '3,81', 'fromLap': 2, 'toLap': 58},
  ],
  'trace': ['pace'],
};

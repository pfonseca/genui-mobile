import '../surface/catalog.dart';

/// One turn of the interface: what the agent decided the screen should be.
///
/// Identical whether it came from a live model, a recorded model response, or
/// (in the fallback path) a fixture — which is what lets the same widget tree,
/// the same tests and the same screenshots serve all three.
class Answer {
  Answer({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.panels,
    required this.trace,
    this.source = 'model',
  });

  final String title, subtitle, badge;
  final List<Panel> panels;

  /// "why this screen" — the model's stated reasoning, shown as a footer.
  final List<String> trace;

  /// Which agent produced it: model, recorded, or local.
  final String source;

  Map<String, Object?> toJson() => {
    'title': title,
    'subtitle': subtitle,
    'badge': badge,
    'panels': [
      for (final p in panels) {'component': p.component, 'props': p.props},
    ],
    'trace': trace,
  };

  static Answer fromJson(Map<String, Object?> j, {String source = 'model'}) => Answer(
    title: j['title'] as String? ?? '',
    subtitle: j['subtitle'] as String? ?? '',
    badge: j['badge'] as String? ?? '',
    panels: [
      for (final p in (j['panels'] as List? ?? const []))
        if (p is Map)
          Panel.of(
            p['component'] as String? ?? '',
            (p['props'] as Map?)?.cast<String, Object?>() ?? const {},
          ),
    ],
    trace: [for (final t in (j['trace'] as List? ?? const [])) '$t'],
    source: source,
  );
}

/// One custom component plus its selector props. Values never travel here.
class Panel {
  Panel(this.component, this.props);
  final String component;
  final Map<String, Object?> props;

  Panel.of(this.component, this.props);
}

/// Turns an [Answer] into A2UI v1.0 messages.
class AnswerSpec {
  AnswerSpec._();

  /// A fresh id per answer: `createSurface` creates, it does not update.
  static String surfaceIdFor(int version) => 'genSurface$version';

  static List<Map<String, Object?>> messages(Answer answer, {int version = 0}) => [
    {
      'version': '1.0',
      'createSurface': {
        'surfaceId': surfaceIdFor(version),
        'catalogId': basicCatalogId,
      },
    },
    {
      'version': '1.0',
      'updateComponents': {
        'surfaceId': surfaceIdFor(version),
        'components': _components(answer),
      },
    },
  ];

  static List<Map<String, Object?>> _components(Answer answer) {
    final ids = <String>[];
    final components = <Map<String, Object?>>[];

    components.add({
      'id': 'header',
      'component': 'RaceHeader',
      'catalogId': raceCatalogId,
      'title': answer.title,
      'subtitle': answer.subtitle,
      'badge': answer.badge,
    });
    ids.add('header');

    for (var i = 0; i < answer.panels.length; i++) {
      final panel = answer.panels[i];
      final id = 'panel$i';
      components.add({
        'id': id,
        'component': panel.component,
        'catalogId': raceCatalogId,
        ...panel.props,
      });
      ids.add(id);
    }

    components.insert(0, {'id': 'root', 'component': 'Column', 'children': ids});
    return components;
  }

  /// `basicCatalog().id`, pinned by a test — a wrong id renders nothing.
  static const basicCatalogId = 'https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json';
}

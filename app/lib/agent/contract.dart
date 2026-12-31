import '../session.dart';
import '../surface/catalog.dart';

/// What the agent returns now: a component **tree**, not a list of panels.
///
/// The model writes A2UI-style components and can nest them freely —
/// `Card > Column > Row > [StatTile, StatTile]` — so the layout is genuinely
/// composed at runtime instead of being folded into a Column by the app.
///
/// `{"components": [{"id": "root", ...}, ...], "trace": ["..."]}`
///
/// Everything that reaches the processor has been through [planFor], which is
/// the only thing standing between a model and the widget tree.
class SurfacePlan {
  SurfacePlan({
    required this.messages,
    required this.trace,
    required this.source,
    this.dropped = const [],
  });

  final List<Map<String, Object?>> messages;
  final List<String> trace;
  final String source;

  /// What the validator removed, and why. Shown in debug, not to users.
  final List<String> dropped;

  bool get isEmpty => messages.isEmpty;
}

/// The vocabulary. A component not in here cannot reach the screen, and a prop
/// not in its set cannot reach the component — which is what stops a model from
/// restyling, renaming, or re-pointing anything.
const componentProps = <String, Set<String>>{
  // racing catalog
  'RaceHeader': {'title', 'subtitle', 'badge'},
  'StatTile': {'label', 'value', 'sub'},
  'VerdictCard': {'title', 'body', 'worked'},
  'PaceChart': {'drivers', 'fromLap', 'toLap'},
  'GapChart': {'lap'},
  'StintRibbon': {'drivers'},
  'TrackMap': {'showCorners'},
  'WeatherStrip': {},
  'StandingsList': {'limit'},
  // basic catalog, allowed so the model can lay out and label
  'Text': {'text'},
  'Column': {'children'},
  'Row': {'children', 'justify'},
  'Card': {'child'},
  'Divider': {},
  'Button': {'child', 'action'},
};

/// `basicCatalog().id` from a2ui_flutter. Pinned by a test: a wrong id renders
/// nothing and says nothing.
const basicCatalogId = 'https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json';

const maxComponents = 200;
const maxDepth = 8;
const maxChildren = 12;

/// Components the app owns, i.e. anything that draws racing data. Their props
/// are selectors and get validated against the session.
const _racing = {
  'RaceHeader',
  'StatTile',
  'VerdictCard',
  'PaceChart',
  'GapChart',
  'StintRibbon',
  'TrackMap',
  'WeatherStrip',
  'StandingsList',
};

int _version = 0;

/// Builds the messages the processor will accept, or an empty plan.
///
/// The surface id is minted here, never taken from the model: `createSurface`
/// creates, so reusing an id would leave the previous screen on display.
SurfacePlan planFor(
  Map<String, Object?> raw,
  Session session, {
  String source = 'model',
}) {
  final dropped = <String>[];
  final incoming = raw['components'];
  if (incoming is! List) {
    return SurfacePlan(messages: const [], trace: const [], source: source, dropped: ['no component list']);
  }

  // 1. shape: name known, id valid and unique, props filtered to the allow-list
  final byId = <String, Map<String, Object?>>{};
  for (final entry in incoming.take(maxComponents + 1)) {
    if (entry is! Map) {
      dropped.add('non-object component');
      continue;
    }
    final name = entry['component'];
    final id = entry['id'];
    if (name is! String || !componentProps.containsKey(name)) {
      dropped.add('unknown component ${name ?? entry['id']}');
      continue;
    }
    if (id is! String || !RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$').hasMatch(id)) {
      dropped.add('bad id ${entry['id']}');
      continue;
    }
    if (byId.containsKey(id)) {
      dropped.add('duplicate id $id');
      continue;
    }

    final props = <String, Object?>{};
    for (final key in componentProps[name]!) {
      final value = entry[key] ?? (entry['props'] is Map ? (entry['props']! as Map)[key] : null);
      if (value != null) props[key] = value;
    }
    byId[id] = {'id': id, 'component': name, ...props};
  }

  if (byId.length > maxComponents) dropped.add('over $maxComponents components');
  if (!byId.containsKey('root')) {
    return SurfacePlan(messages: const [], trace: const [], source: source, dropped: ['no root']);
  }

  // 2. walk from the root and build the tree the processor can actually accept:
  //    dangling refs, cycles and second-parent references are stripped from the
  //    parent lists rather than left for the A2UI validator to reject wholesale.
  final kept = <Map<String, Object?>>[];
  final visited = <String>{};

  Map<String, Object?>? walk(String id, int depth, Set<String> ancestors) {
    if (depth > maxDepth) {
      dropped.add('deeper than $maxDepth at $id');
      return null;
    }
    if (ancestors.contains(id)) {
      dropped.add('cycle at $id');
      return null;
    }
    final node = byId[id];
    if (node == null) {
      dropped.add('missing component $id');
      return null;
    }
    if (visited.contains(id)) {
      dropped.add('$id referenced twice');
      return null;
    }
    visited.add(id);

    final name = node['component']! as String;

    if (_racing.contains(name)) {
      final cleaned = _cleanSelectors(node, session, dropped);
      if (cleaned != null) kept.add({...cleaned, 'catalogId': raceCatalogId});
      return cleaned;
    }

    // basic layout node: emit it first (pre-order, so root leads the list), then
    // fill in the children the walk survived.
    final out = <String, Object?>{'id': id, 'component': name, 'catalogId': basicCatalogId};
    for (final key in componentProps[name]!) {
      if (key == 'children' || key == 'child') continue;
      final value = node[key];
      if (value != null) out[key] = value;
    }
    kept.add(out);

    final inner = {...ancestors, id};
    var childRefs = <String>[];
    final single = node['child'];
    if (single is String) childRefs.add(single);
    final many = node['children'];
    if (many is List) childRefs.addAll(many.whereType<String>());
    if (childRefs.length > maxChildren) {
      dropped.add('$id has more than $maxChildren children');
      childRefs = childRefs.take(maxChildren).toList();
    }

    final keptChildren = <String>[];
    for (final ref in childRefs) {
      if (walk(ref, depth + 1, inner) != null) keptChildren.add(ref);
    }

    if (single is String) {
      if (keptChildren.isEmpty) {
        dropped.add('$id lost its only child');
        kept.remove(out);
        return null;
      }
      out['child'] = keptChildren.first;
    } else if (many is List) {
      out['children'] = keptChildren;
    }

    return out;
  }

  walk('root', 0, <String>{});
  if (kept.isEmpty) {
    return SurfacePlan(messages: const [], trace: const [], source: source, dropped: dropped);
  }

  final surfaceId = 'genSurface${++_version}';
  return SurfacePlan(
    messages: [
      {
        'version': '1.0',
        'createSurface': {'surfaceId': surfaceId, 'catalogId': basicCatalogId},
      },
      {
        'version': '1.0',
        'updateComponents': {'surfaceId': surfaceId, 'components': kept},
      },
    ],
    trace: [if (raw['trace'] is List) for (final t in raw['trace']! as List) '$t'],
    source: source,
    dropped: dropped,
  );
}

/// Returns the node with only resolvable selectors, or null if there is nothing
/// left worth drawing. A panel whose data cannot be found is dropped rather
/// than rendered as an empty box that looks like a bug.
Map<String, Object?>? _cleanSelectors(Map<String, Object?> node, Session session, List<String> dropped) {
  final out = <String, Object?>{...node};
  final name = node['component'];

  final drivers = node['drivers'];
  if (drivers != null) {
    final numbers = <int>[
      if (drivers is String)
        for (final part in drivers.split(','))
          if (int.tryParse(part.trim()) != null) int.parse(part.trim()),
      if (drivers is List) ...drivers.whereType<num>().map((n) => n.toInt()),
    ].where((n) => session.drivers.any((d) => d.number == n)).toList();
    if (numbers.isEmpty) {
      dropped.add('$name: no known drivers in $drivers');
      return null;
    }
    out['drivers'] = numbers.join(',');
  }

  final laps = session.result.isEmpty ? 1 : session.result.first.laps;
  for (final key in ['lap', 'fromLap', 'toLap']) {
    final raw = node[key];
    if (raw == null) continue;
    final value = raw is num ? raw.toInt() : int.tryParse('$raw');
    if (value == null) {
      dropped.add('$name: $key is not a number');
      return null;
    }
    out[key] = value.clamp(1, laps);
  }

  final limit = node['limit'];
  if (limit != null) {
    final value = limit is num ? limit.toInt() : int.tryParse('$limit');
    if (value == null) {
      dropped.add('$name: limit is not a number');
      return null;
    }
    out['limit'] = value.clamp(1, 20);
  }

  return out;
}

/// The surface id minted by the last plan, for tests and logging.
String get lastSurfaceId => 'genSurface$_version';

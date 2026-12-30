import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:json_schema_builder/json_schema_builder.dart';
import 'package:material_ui/material_ui.dart';

import '../session.dart';
import '../panels.dart';

/// The catalog the agent is allowed to compose from.
///
/// Two things are deliberate: every component takes **selectors** (driver
/// codes, lap numbers), never values, so a model cannot invent a lap time; and
/// the basic catalog is registered alongside this one, so the agent can build
/// layout (Column/Row/Card/Text/Button) around the racing parts.
const raceCatalogId = 'https://github.com/pfonseca/f1-race-lab/catalog.json';

CatalogImplementation raceCatalog(Session session) => CatalogImplementation(
  id: raceCatalogId,
  protocolVersion: A2uiProtocolVersion.v1_0,
  components: [
    ComponentImplementation(
      name: 'RaceHeader',
      schema: Schema.object(
        properties: {
          'title': CommonSchemasV1.dynamicString,
          'subtitle': CommonSchemasV1.dynamicString,
          'badge': CommonSchemasV1.dynamicString,
        },
        required: ['title'],
      ),
      builder: (context, node, props, buildChild) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    props.string('title') ?? '',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                  ),
                ),
                if ((props.string('badge') ?? '').isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      props.string('badge')!.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
            if ((props.string('subtitle') ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  props.string('subtitle')!,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
    ComponentImplementation(
      name: 'StatTile',
      schema: Schema.object(
        properties: {
          'label': CommonSchemasV1.dynamicString,
          'value': CommonSchemasV1.dynamicString,
          'sub': CommonSchemasV1.dynamicString,
        },
        required: ['label', 'value'],
      ),
      builder: (context, node, props, buildChild) => StatTile(
        label: props.string('label') ?? '',
        value: props.string('value') ?? '—',
        sub: props.string('sub'),
      ),
    ),
    ComponentImplementation(
      name: 'VerdictCard',
      schema: Schema.object(
        properties: {
          'title': CommonSchemasV1.dynamicString,
          'body': CommonSchemasV1.dynamicString,
          'worked': CommonSchemasV1.dynamicBoolean,
        },
        required: ['title', 'body'],
      ),
      builder: (context, node, props, buildChild) => VerdictCard(
        title: props.string('title') ?? '',
        body: props.string('body') ?? '',
        worked: props.boolean('worked') ?? true,
      ),
    ),
    ComponentImplementation(
      name: 'PaceChart',
      schema: Schema.object(
        properties: {
          'drivers': CommonSchemasV1.dynamicString,
          'fromLap': CommonSchemasV1.dynamicNumber,
          'toLap': CommonSchemasV1.dynamicNumber,
        },
        required: ['drivers'],
      ),
      builder: (context, node, props, buildChild) => PaceChart(
        session: session,
        drivers: _numbers(props.string('drivers')),
        fromLap: (props.number('fromLap') ?? 1).toInt(),
        toLap: (props.number('toLap') ?? 999).toInt(),
      ),
    ),
    ComponentImplementation(
      name: 'GapChart',
      schema: Schema.object(
        properties: {'lap': CommonSchemasV1.dynamicNumber},
        required: ['lap'],
      ),
      builder: (context, node, props, buildChild) => GapChart(
        session: session,
        lap: (props.number('lap') ?? 1).toInt(),
      ),
    ),
    ComponentImplementation(
      name: 'StintRibbon',
      schema: Schema.object(
        properties: {'drivers': CommonSchemasV1.dynamicString},
        required: ['drivers'],
      ),
      builder: (context, node, props, buildChild) => StintRibbon(
        session: session,
        drivers: _numbers(props.string('drivers')),
      ),
    ),
    ComponentImplementation(
      name: 'TrackMap',
      schema: Schema.object(properties: {'showCorners': CommonSchemasV1.dynamicBoolean}),
      builder: (context, node, props, buildChild) => TrackMap(
        session: session,
        corners: props.boolean('showCorners') ?? true,
      ),
    ),
    ComponentImplementation(
      name: 'WeatherStrip',
      schema: Schema.object(properties: const {}),
      builder: (context, node, props, buildChild) => WeatherStrip(session: session),
    ),
    ComponentImplementation(
      name: 'StandingsList',
      schema: Schema.object(properties: {'limit': CommonSchemasV1.dynamicNumber}),
      builder: (context, node, props, buildChild) => StandingsList(
        session: session,
        limit: (props.number('limit') ?? 5).toInt(),
      ),
    ),
  ],
);

/// "1,4,16" -> [1, 4, 16]
List<int> _numbers(String? csv) => [
  if (csv != null)
    for (final part in csv.split(','))
      if (int.tryParse(part.trim()) != null) int.parse(part.trim()),
];

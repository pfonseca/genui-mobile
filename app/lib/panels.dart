import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'analysis.dart';
import 'session.dart';
import 'format.dart';

/// Shared look for the custom components: same radius, same border, same
/// padding, so a surface assembled by an agent still feels like one app.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: child,
    );
  }
}

class PanelTitle extends StatelessWidget {
  const PanelTitle(this.text, {super.key, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: TextStyle(
                color: scheme.onSurface.withValues(alpha: 0.62),
                fontSize: 11,
                letterSpacing: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(
                color: scheme.onSurface.withValues(alpha: 0.45),
                fontSize: 11,
                letterSpacing: 0.6,
              ),
            ),
        ],
      ),
    );
  }
}

/// KPI tile — the agent's cheapest useful component.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.sub, this.accent});

  final String label, value;
  final String? sub;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: scheme.onSurface.withValues(alpha: 0.55),
              fontSize: 10,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: accent ?? scheme.onSurface,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(
              sub!,
              style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.5), fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

/// A verdict the agent reached, with the tone of that verdict.
class VerdictCard extends StatelessWidget {
  const VerdictCard({super.key, required this.title, required this.body, this.worked = true});

  final String title, body;
  final bool worked;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = worked ? const Color(0xFF3FBF55) : scheme.error;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(width: 3, height: 38, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.7), fontSize: 13, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pace delta: seconds off the fastest lap in the window, 3-lap smoothed.
///
/// Not raw lap times — over a race those swing 3 s with fuel and tyre age and a
/// chart of them is noise. Delta-to-fastest is the shape an engineer reads, and
/// best-at-the-top matches every timing screen people already know.
class PaceChart extends StatelessWidget {
  const PaceChart({super.key, required this.session, required this.drivers, this.fromLap = 1, this.toLap = 999});

  final Session session;
  final List<int> drivers;
  final int fromLap, toLap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final raw = <int, List<Lap>>{};
    for (final number in drivers) {
      final laps = session
          .lapsOf(number)
          .where((l) => !l.pitOut && l.lap >= fromLap && l.lap <= toLap)
          .toList()
        ..sort((a, b) => a.lap.compareTo(b.lap));
      if (laps.isNotEmpty) raw[number] = laps;
    }
    if (raw.isEmpty) return const _Empty('No clean laps in that window.');

    var fastest = double.infinity;
    for (final laps in raw.values) {
      for (final lap in laps) {
        if (lap.time < fastest) fastest = lap.time;
      }
    }
    if (!fastest.isFinite) return const _Empty('No clean laps in that window.');

    // 3-lap rolling mean per driver: takes the tyre and fuel saw-tooth out
    // without inventing laps. Outliers are not dropped here — the painter
    // clips them, so the line stays continuous instead of fragmenting.
    final series = <_Series>[];
    for (final entry in raw.entries) {
      final laps = entry.value;
      final points = <(double, double)>[];
      for (var i = 0; i < laps.length; i++) {
        final from = i >= 1 ? i - 1 : 0;
        final to = i + 2 <= laps.length ? i + 2 : laps.length;
        final mean = laps.sublist(from, to).map((l) => l.time).reduce((a, b) => a + b) / (to - from);
        points.add((laps[i].lap.toDouble(), mean - fastest));
      }
      if (points.isNotEmpty) series.add(_Series(session.driver(entry.key), points));
    }
    if (series.isEmpty) return const _Empty('No clean laps in that window.');

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelTitle(
            'Pace delta',
            trailing: 'laps ${series.first.points.first.$1.toInt()}–${series.last.points.last.$1.toInt()} · vs ${Fmt.lap(fastest)}',
          ),
          SizedBox(
            height: 170,
            child: CustomPaint(
              painter: _LinePainter(series: series, grid: scheme.onSurface.withValues(alpha: 0.08)),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final s in series)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: Color(s.driver.argb), shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text(s.driver.code, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 4),
                    Text(
                      '+${s.points.map((p) => p.$2).reduce((a, b) => a < b ? a : b).toStringAsFixed(2)}',
                      style: TextStyle(
                        color: scheme.onSurface.withValues(alpha: 0.55),
                        fontSize: 11,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Series {
  _Series(this.driver, this.points);
  final Driver driver;
  final List<(double, double)> points;
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.series, required this.grid});

  final List<_Series> series;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    var minX = double.infinity, maxX = -double.infinity, maxY = -double.infinity;
    for (final s in series) {
      for (final p in s.points) {
        minX = math.min(minX, p.$1);
        maxX = math.max(maxX, p.$1);
        maxY = math.max(maxY, p.$2);
      }
    }
    if (!minX.isFinite || maxX == minX) return;
    // Cap the scale: a safety-car lap would otherwise squash every real gap
    // into the top two pixels. Anything beyond the cap simply leaves the plot.
    final top = maxY.clamp(0.5, 6.0) * 1.1;

    Offset at(double x, double y) => Offset(
      (x - minX) / (maxX - minX) * size.width,
      y / top * size.height,
    );

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final gridPaint = Paint()..color = grid..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    void label(String text, Offset at, {bool right = false, Color? colour}) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: 9,
            color: colour ?? const Color(0xFF6B7280),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, right ? Offset(at.dx - painter.width, at.dy) : at);
    }

    // Axes are labelled at the corners: delta on the left, lap numbers on the
    // right. Enough to read the chart without a legend hunt.
    label('+0.00', const Offset(0, 1));
    label('+${top.toStringAsFixed(1)}', Offset(0, size.height - 12));


    for (final s in series) {
      final paint = Paint()
        ..color = Color(s.driver.argb)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      final path = Path();
      double? previousLap;
      for (final p in s.points) {
        final o = at(p.$1, p.$2);
        // A dropped lap leaves a hole: never draw a line across it.
        if (previousLap == null || p.$1 - previousLap > 1.01) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
        previousLap = p.$1;
      }
      canvas.drawPath(path, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) => old.series != series;
}

/// Gap to the leader at a given lap, as proportional bars.
class GapChart extends StatelessWidget {
  const GapChart({super.key, required this.session, required this.lap});

  final Session session;
  final int lap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final analysis = Analysis(session);
    final gaps = analysis.gapsAtLap(lap);
    if (gaps.isEmpty) return const _Empty('No data for that lap.');

    final maxGap = gaps.map((g) => g.gap).reduce(math.max);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelTitle('Gap to leader', trailing: 'end of lap $lap'),
          for (final g in gaps.take(10))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 42,
                    child: Text(
                      session.driver(g.driver).code,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: maxGap == 0 ? 0 : (g.gap / maxGap).clamp(0.02, 1.0),
                        minHeight: 8,
                        backgroundColor: scheme.onSurface.withValues(alpha: 0.06),
                        valueColor: AlwaysStoppedAnimation(Color(session.driver(g.driver).argb)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 72,
                    child: Text(
                      Fmt.gap(g.gap),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurface.withValues(alpha: 0.75),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Compound-by-lap ribbon with pit markers — the strategy shape at a glance.
class StintRibbon extends StatelessWidget {
  const StintRibbon({super.key, required this.session, required this.drivers});

  final Session session;
  final List<int> drivers;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = session.result.isEmpty ? 0 : session.result.first.laps;
    if (total == 0 || drivers.isEmpty) return const _Empty('No stint data.');

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelTitle('Strategy', trailing: '$total laps'),
          for (final number in drivers)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 42,
                    child: Text(
                      session.driver(number).code,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        for (var lap = 1; lap <= total; lap++)
                          Expanded(
                            child: Container(
                              height: 14,
                              margin: const EdgeInsets.only(right: 0.6),
                              decoration: BoxDecoration(
                                color: Fmt.compound(_compoundAt(number, lap)),
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 34,
                    child: Text(
                      '${session.pitsOf(number).length}×',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 11, color: scheme.onSurface.withValues(alpha: 0.55)),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            children: [
              for (final c in _compoundsUsed())
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 9, height: 9, decoration: BoxDecoration(color: Fmt.compound(c), shape: BoxShape.circle)),
                    const SizedBox(width: 5),
                    Text(c, style: TextStyle(fontSize: 10, color: scheme.onSurface.withValues(alpha: 0.55), letterSpacing: 0.5)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _compoundAt(int driver, int lap) {
    for (final s in session.stintsOf(driver)) {
      if (lap >= s.from && lap <= s.to) return s.compound;
    }
    return 'UNKNOWN';
  }

  List<String> _compoundsUsed() {
    final seen = <String>{};
    for (final d in drivers) {
      for (final s in session.stintsOf(d)) {
        seen.add(s.compound);
      }
    }
    return seen.toList()..sort();
  }
}

/// Circuit outline from MultiViewer geometry, drawn as the app's backdrop for
/// the session. Rotated by the circuit's own `rotation` so the layout reads the
/// way the broadcast maps do.
class TrackMap extends StatelessWidget {
  const TrackMap({super.key, required this.session, this.corners = true});

  final Session session;
  final bool corners;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Panel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelTitle('Circuit', trailing: session.meta.circuit),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 168),
            child: AspectRatio(
              aspectRatio: 1.9,
              child: CustomPaint(
                painter: _TrackPainter(
                  track: session.track,
                  stroke: scheme.onSurface.withValues(alpha: 0.45),
                  cornerColor: scheme.onSurface.withValues(alpha: 0.55),
                  showCorners: corners,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter({required this.track, required this.stroke, required this.cornerColor, required this.showCorners});

  final Track track;
  final Color stroke, cornerColor;
  final bool showCorners;

  @override
  void paint(Canvas canvas, Size size) {
    if (track.points.isEmpty) return;

    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final p in track.points) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    final spanX = math.max(maxX - minX, 1);
    final spanY = math.max(maxY - minY, 1);
    final scale = math.min(size.width / spanX, size.height / spanY) * 0.94;
    final dx = (size.width - spanX * scale) / 2;
    final dy = (size.height - spanY * scale) / 2;
    final cx = size.width / 2, cy = size.height / 2;

    Offset project(double x, double y) {
      // Normalise, flip y (SVG/canvas grow down), then apply the circuit rotation.
      final nx = (x - minX) * scale + dx - cx;
      final ny = (maxY - y) * scale + dy - cy;
      final radians = track.rotation * math.pi / 180;
      final rx = nx * math.cos(radians) - ny * math.sin(radians);
      final ry = nx * math.sin(radians) + ny * math.cos(radians);
      return Offset(rx + cx, ry + cy);
    }

    final path = Path();
    for (var i = 0; i < track.points.length; i++) {
      final o = project(track.points[i].x, track.points[i].y);
      if (i == 0) {
        path.moveTo(o.dx, o.dy);
      } else {
        path.lineTo(o.dx, o.dy);
      }
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeJoin = StrokeJoin.round,
    );

    if (!showCorners) return;
    final dot = Paint()..color = cornerColor;
    for (final c in track.corners) {
      canvas.drawCircle(project(c.x, c.y), 1.6, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _TrackPainter old) => old.track != track;
}

/// Air/track temperature and wind across the session.
class WeatherStrip extends StatelessWidget {
  const WeatherStrip({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final analysis = Analysis(session);
    final peak = analysis.weatherPeak;
    final first = session.weather.isEmpty ? null : session.weather.first;
    final last = session.weather.isEmpty ? null : session.weather.last;

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelTitle('Conditions', trailing: last?.at ?? ''),
          Row(
            children: [
              _cell(
                context,
                'AIR',
                first == null || last == null
                    ? '—'
                    : '${first.air.toStringAsFixed(1)}° → ${last.air.toStringAsFixed(1)}°',
              ),
              _cell(context, 'TRACK', peak == null ? '—' : 'peak ${Fmt.temp(peak.track)}'),
              _cell(context, 'WIND', last == null ? '—' : '${last.wind.toStringAsFixed(1)} m/s'),
              _cell(context, 'RAIN', session.weather.any((w) => w.rain) ? 'yes' : 'none'),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            session.weather.isEmpty
                ? 'No weather rows in this fixture.'
                : '${session.weather.length} minute samples, first reading ${session.weather.first.at}.',
            style: TextStyle(fontSize: 11, color: scheme.onSurface.withValues(alpha: 0.45)),
          ),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10, letterSpacing: 1.1, color: scheme.onSurface.withValues(alpha: 0.45))),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Finishing order with the gap column the official timing shows.
class StandingsList extends StatelessWidget {
  const StandingsList({super.key, required this.session, this.limit = 5});

  final Session session;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelTitle('Result', trailing: 'top $limit'),
          for (final r in session.result.take(limit))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    child: Text(
                      r.position == null ? '–' : '${r.position}',
                      style: TextStyle(fontSize: 12, color: scheme.onSurface.withValues(alpha: 0.5), fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
                  Container(
                    width: 3,
                    height: 16,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: Color(session.driver(r.driver).argb),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(session.driver(r.driver).code, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                  Expanded(
                    child: Text(
                      session.driver(r.driver).team,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: scheme.onSurface.withValues(alpha: 0.5)),
                    ),
                  ),
                  Text(
                    r.position == 1
                        ? 'WINNER'
                        : (r.gap != null ? Fmt.gap(r.gap!) : (r.gapText ?? r.status)),
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurface.withValues(alpha: 0.75),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Panel(
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 16, color: scheme.onSurface.withValues(alpha: 0.4)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(fontSize: 12, color: scheme.onSurface.withValues(alpha: 0.6))),
          ),
        ],
      ),
    );
  }
}

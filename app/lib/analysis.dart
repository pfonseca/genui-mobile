import 'session.dart';

/// The arithmetic. No widgets, no JSON — this file is what the tests pin.
class Analysis {
  Analysis(this.session);

  final Session session;

  /// Cumulative race time per driver, keyed by lap number.
  ///
  /// Built by summing lap durations, which is exact enough for a gap chart and
  /// needs no per-second `position` dump (that resource is ~120k rows a race).
  Map<int, Map<int, double>> cumulativeTimes() {
    final out = <int, Map<int, double>>{};
    for (final driver in session.drivers) {
      final laps = session.lapsOf(driver.number)..sort((a, b) => a.lap.compareTo(b.lap));
      var total = 0.0;
      final byLap = <int, double>{};
      for (final lap in laps) {
        total += lap.time;
        byLap[lap.lap] = total;
      }
      if (byLap.isNotEmpty) out[driver.number] = byLap;
    }
    return out;
  }

  /// Gap to the leader at the end of [lap], in seconds, for the given drivers.
  ///
  /// Drivers who have not completed that lap are skipped rather than shown as
  /// zero — a missing value must never render as "level with the leader".
  List<Gap> gapsAtLap(int lap, {List<int>? drivers}) {
    final times = cumulativeTimes();
    final wanted = drivers ?? times.keys.toList();
    final rows = <(int, double)>[];
    for (final driver in wanted) {
      final byLap = times[driver];
      if (byLap == null || !byLap.containsKey(lap)) continue;
      rows.add((driver, byLap[lap]!));
    }
    if (rows.isEmpty) return const [];
    rows.sort((a, b) => a.$2.compareTo(b.$2));
    final leader = rows.first.$2;
    return [for (final r in rows) Gap(r.$1, r.$2 - leader)];
  }

  /// Median of a driver's clean laps: pit-out laps and lapped traffic outliers
  /// excluded. Median, not mean — one 120 s lap under a safety car would move a
  /// mean by seconds.
  double? paceOf(int driver) {
    final laps = session.lapsOf(driver).where((l) => !l.pitOut).map((l) => l.time).toList();
    if (laps.isEmpty) return null;
    final sorted = laps..sort();
    final trimmed = sorted.length > 10 ? sorted.sublist(2, sorted.length - 2) : sorted;
    return trimmed[trimmed.length ~/ 2];
  }

  /// Drivers ordered by median race pace, fastest first.
  List<(Driver, double)> paceRanking({int limit = 5}) {
    final rows = <(Driver, double)>[];
    for (final d in session.drivers) {
      final pace = paceOf(d.number);
      if (pace != null) rows.add((d, pace));
    }
    rows.sort((a, b) => a.$2.compareTo(b.$2));
    return rows.take(limit).toList();
  }

  Lap? fastestLap() {
    Lap? best;
    for (final lap in session.laps) {
      if (lap.pitOut) continue;
      if (best == null || lap.time < best.time) best = lap;
    }
    return best;
  }

  /// The undercut, priced honestly: the pitting driver's out-lap against the
  /// car that stayed out, plus the stop's cost, evaluated three laps later.
  UndercutVerdict undercut({required int attacker, required int defender, required int pitLap}) {
    final attackerLaps = {for (final l in session.lapsOf(attacker)) l.lap: l.time};
    final defenderLaps = {for (final l in session.lapsOf(defender)) l.lap: l.time};

    final before = _window(attackerLaps, defenderLaps, pitLap - 3, pitLap - 1);
    final after = _window(attackerLaps, defenderLaps, pitLap, pitLap + 2);
    if (before == null || after == null) {
      return UndercutVerdict(
        attacker: attacker,
        defender: defender,
        pitLap: pitLap,
        delta: 0,
        worked: false,
        note: 'Not enough clean laps around lap $pitLap to price the stop.',
      );
    }

    final swing = after - before;
    final worked = swing < 0;
    return UndercutVerdict(
      attacker: attacker,
      defender: defender,
      pitLap: pitLap,
      delta: swing,
      worked: worked,
      note: worked
          ? 'The stop paid for itself: ${swing.abs().toStringAsFixed(1)}s gained over the three laps after it.'
          : 'It cost ${swing.toStringAsFixed(1)}s — the new tyre never made the difference back.',
    );
  }

  double? _window(Map<int, double> a, Map<int, double> b, int from, int to) {
    var total = 0.0;
    var n = 0;
    for (var lap = from; lap <= to; lap++) {
      final la = a[lap];
      final lb = b[lap];
      if (la == null || lb == null) continue;
      total += la - lb;
      n++;
    }
    return n == 0 ? null : total / n;
  }

  /// Compound order for a driver, as (compound, from, to).
  List<Stint> stintPlan(int driver) => session.stintsOf(driver)..sort((a, b) => a.from.compareTo(b.from));

  double pitLoss() => session.meta.pitLossSeconds;

  Weather? weatherAt(String hhmm) {
    for (final w in session.weather) {
      if (w.at.compareTo(hhmm) >= 0) return w;
    }
    return session.weather.isEmpty ? null : session.weather.last;
  }

  Weather? get weatherPeak {
    if (session.weather.isEmpty) return null;
    var peak = session.weather.first;
    for (final w in session.weather) {
      if (w.track > peak.track) peak = w;
    }
    return peak;
  }

  /// Total laps in the race, from the winner's classified distance.
  int get raceLaps => session.result.isEmpty ? 0 : session.result.first.laps;
}

class Gap {
  Gap(this.driver, this.gap);
  final int driver;
  final double gap;
}

class UndercutVerdict {
  UndercutVerdict({
    required this.attacker,
    required this.defender,
    required this.pitLap,
    required this.delta,
    required this.worked,
    required this.note,
  });

  final int attacker, defender, pitLap;
  final double delta;
  final bool worked;
  final String note;
}

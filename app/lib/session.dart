import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Typed view over the committed fixture (see scripts/fetch_session.py).
///
/// Every widget in this app reads from here. Selectors in an A2UI document
/// resolve against this object, so a model can ask for "lap times for VER,
/// laps 40..52" but can never supply the numbers itself.
class Session {
  Session({
    required this.meta,
    required this.drivers,
    required this.laps,
    required this.stints,
    required this.pits,
    required this.weather,
    required this.result,
    required this.track,
  });

  final SessionMeta meta;
  final List<Driver> drivers;
  final List<Lap> laps;
  final List<Stint> stints;
  final List<PitStop> pits;
  final List<Weather> weather;
  final List<Result> result;
  final Track track;

  static Session? _cached;

  static Future<Session> load() async =>
      _cached ??= Session.fromJson(jsonDecode(await rootBundle.loadString('assets/fixtures/session.json')));

  factory Session.fromJson(Map<String, Object?> json) => Session(
    meta: SessionMeta.fromJson(json['meta']! as Map<String, Object?>),
    drivers: [for (final d in json['drivers']! as List) Driver.fromJson(d as Map<String, Object?>)],
    laps: [for (final l in json['laps']! as List) Lap.fromJson(l as Map<String, Object?>)],
    stints: [for (final s in json['stints']! as List) Stint.fromJson(s as Map<String, Object?>)],
    pits: [for (final p in json['pits']! as List) PitStop.fromJson(p as Map<String, Object?>)],
    weather: [for (final w in json['weather']! as List) Weather.fromJson(w as Map<String, Object?>)],
    result: [for (final r in json['result']! as List) Result.fromJson(r as Map<String, Object?>)],
    track: Track.fromJson(json['track']! as Map<String, Object?>),
  );

  Driver driver(int number) => drivers.firstWhere(
    (d) => d.number == number,
    orElse: () => Driver(number: number, code: '?$number', name: 'Driver $number', team: '—', colour: '#888888'),
  );

  Driver? byCode(String code) {
    final wanted = code.trim().toUpperCase();
    for (final d in drivers) {
      if (d.code == wanted) return d;
    }
    return null;
  }

  List<Lap> lapsOf(int driver) => [for (final l in laps) if (l.driver == driver) l];
  List<Stint> stintsOf(int driver) => [for (final s in stints) if (s.driver == driver) s];
  List<PitStop> pitsOf(int driver) => [for (final p in pits) if (p.driver == driver) p];

  /// Finishing order, leaders first.
  List<Result> get podium => result.take(3).toList();

  List<Driver> get topDrivers => [for (final r in result.take(5)) driver(r.driver)];
}

class SessionMeta {
  SessionMeta({
    required this.race,
    required this.circuit,
    required this.location,
    required this.country,
    required this.date,
    required this.round,
    required this.pitLossSeconds,
    required this.source,
  });

  final String race, circuit, location, country, date;
  final int? round;
  final double pitLossSeconds;
  final String source;

  factory SessionMeta.fromJson(Map<String, Object?> j) => SessionMeta(
    race: j['race'] as String? ?? 'Grand Prix',
    circuit: j['circuit'] as String? ?? '',
    location: j['location'] as String? ?? '',
    country: j['country'] as String? ?? '',
    date: j['date'] as String? ?? '',
    round: (j['round'] as num?)?.toInt(),
    pitLossSeconds: _pitLoss(j['pit_loss_s']),
    source: j['source'] as String? ?? 'OpenF1',
  );

  static double _pitLoss(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw is Map && raw['normal'] != null) {
      return double.tryParse('${raw['normal']}') ?? 21.0;
    }
    return 21.0;
  }
}

class Driver {
  Driver({
    required this.number,
    required this.code,
    required this.name,
    required this.team,
    required this.colour,
  });

  final int number;
  final String code, name, team, colour;

  int get argb {
    final hex = colour.replaceFirst('#', '');
    return int.parse('FF$hex', radix: 16);
  }

  factory Driver.fromJson(Map<String, Object?> j) => Driver(
    number: (j['n'] as num).toInt(),
    code: j['code'] as String? ?? '?',
    name: j['name'] as String? ?? '',
    team: j['team'] as String? ?? '',
    colour: j['colour'] as String? ?? '#888888',
  );
}

class Lap {
  Lap({required this.driver, required this.lap, required this.time, this.s1, this.s2, this.s3, this.pitOut = false});

  final int driver, lap;
  final double time;
  final double? s1, s2, s3;
  final bool pitOut;

  factory Lap.fromJson(Map<String, Object?> j) => Lap(
    driver: (j['d'] as num).toInt(),
    lap: (j['lap'] as num).toInt(),
    time: (j['t'] as num).toDouble(),
    s1: (j['s1'] as num?)?.toDouble(),
    s2: (j['s2'] as num?)?.toDouble(),
    s3: (j['s3'] as num?)?.toDouble(),
    pitOut: j['out'] as bool? ?? false,
  );
}

class Stint {
  Stint({required this.driver, required this.number, required this.from, required this.to, required this.compound, required this.age});

  final int driver, number, from, to;
  final String compound;
  final int age;

  int get length => to - from + 1;

  factory Stint.fromJson(Map<String, Object?> j) => Stint(
    driver: (j['d'] as num).toInt(),
    number: (j['n'] as num).toInt(),
    from: (j['from'] as num).toInt(),
    to: (j['to'] as num).toInt(),
    compound: j['compound'] as String? ?? 'UNKNOWN',
    age: (j['age'] as num?)?.toInt() ?? 0,
  );
}

class PitStop {
  PitStop({required this.driver, required this.lap, required this.stop, required this.lane});

  final int driver, lap;
  final double? stop, lane;

  factory PitStop.fromJson(Map<String, Object?> j) => PitStop(
    driver: (j['d'] as num).toInt(),
    lap: (j['lap'] as num?)?.toInt() ?? 0,
    stop: (j['stop'] as num?)?.toDouble(),
    lane: (j['lane'] as num?)?.toDouble(),
  );
}

class Weather {
  Weather({required this.at, required this.air, required this.track, required this.rain, required this.wind});

  final String at;
  final double air, track, wind;
  final bool rain;

  factory Weather.fromJson(Map<String, Object?> j) => Weather(
    at: j['at'] as String? ?? '',
    air: (j['air'] as num?)?.toDouble() ?? 0,
    track: (j['track'] as num?)?.toDouble() ?? 0,
    rain: j['rain'] as bool? ?? false,
    wind: (j['wind'] as num?)?.toDouble() ?? 0,
  );
}

class Result {
  Result({
    required this.position,
    required this.driver,
    required this.laps,
    required this.points,
    required this.gap,
    required this.gapText,
    required this.status,
  });

  /// Null for a car that did not finish — never render it as P0.
  final int? position;
  final int driver, laps;
  final double points;

  /// Null when OpenF1 reports a lapped gap ("+2 LAPS") instead of seconds.
  final double? gap;
  final String? gapText;
  final String status;

  bool get classified => status == 'classified';

  factory Result.fromJson(Map<String, Object?> j) => Result(
    position: (j['pos'] as num?)?.toInt(),
    driver: (j['d'] as num).toInt(),
    laps: (j['laps'] as num?)?.toInt() ?? 0,
    points: (j['pts'] as num?)?.toDouble() ?? 0,
    gap: (j['gap'] as num?)?.toDouble(),
    gapText: j['gapText'] as String?,
    status: j['status'] as String? ?? 'classified',
  );
}

class Track {
  Track({required this.rotation, required this.points, required this.corners});

  final double rotation;
  final List<TrackPoint> points;
  final List<Corner> corners;

  factory Track.fromJson(Map<String, Object?> j) => Track(
    rotation: (j['rotation'] as num?)?.toDouble() ?? 0,
    points: [
      for (final p in j['points']! as List)
        TrackPoint(((p as List)[0] as num).toDouble(), (p[1] as num).toDouble()),
    ],
    corners: [for (final c in j['corners']! as List) Corner.fromJson(c as Map<String, Object?>)],
  );
}

class TrackPoint {
  const TrackPoint(this.x, this.y);
  final double x, y;
}

class Corner {
  Corner({required this.number, required this.x, required this.y});

  final int number;
  final double x, y;

  factory Corner.fromJson(Map<String, Object?> j) => Corner(
    number: (j['n'] as num).toInt(),
    x: (j['x'] as num).toDouble(),
    y: (j['y'] as num).toDouble(),
  );
}

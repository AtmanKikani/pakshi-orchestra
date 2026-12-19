import 'dart:convert';

import 'package:flutter/services.dart';

const roleFamilies = ['percussion', 'bass', 'melody', 'texture'];

class CallUnit {
  final String asset;
  final int xc;
  final int durationMs;
  final double attackMs;
  final double flatness;
  final bool pitched;
  final double rootMidi;
  final double rootHz;
  final double snr;
  final Map<String, double> roles;
  CallUnit.fromJson(String base, Map<String, dynamic> j)
      : asset = '$base/${j['file']}',
        xc = j['xc'] as int,
        durationMs = j['durationMs'] as int,
        attackMs = (j['attackMs'] as num).toDouble(),
        flatness = (j['flatness'] as num).toDouble(),
        pitched = j['pitched'] as bool,
        rootMidi = (j['rootMidi'] as num).toDouble(),
        rootHz = (j['rootHz'] as num).toDouble(),
        snr = (j['snr'] as num).toDouble(),
        roles = (j['roles'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble()));
}

class Recording {
  final int xc;
  final String recordist, license, type, quality, place, country, format, url;
  final int originalRate;
  Recording.fromJson(Map<String, dynamic> j)
      : xc = j['xc'] as int,
        recordist = j['recordist'] as String? ?? '',
        license = j['license'] as String? ?? '',
        type = j['type'] as String? ?? '',
        quality = j['quality'] as String? ?? '',
        place = j['place'] as String? ?? '',
        country = j['country'] as String? ?? '',
        format = j['originalFormat'] as String? ?? '',
        url = j['url'] as String? ?? '',
        originalRate = j['originalRate'] as int? ?? 0;

  /// "CC BY-NC-SA 4.0" from a creativecommons.org URL.
  String get licenseShort {
    final m = RegExp(r'licenses/([a-z\-]+)/([\d.]+)').firstMatch(license);
    return m == null ? license : 'CC ${m.group(1)!.toUpperCase()} ${m.group(2)}';
  }
}

class Species {
  final String code, common, scientific, family;
  final String suggestedRole;
  final int recentSightings;
  final String? photoAsset, photoCredit, photoLicense, wikipedia, status;
  final List<CallUnit> units;
  final List<Recording> recordings;
  final List<List<double>> motif; // [startSec, durSec, midi, velocity]
  final Map<String, double> roleScores;

  Species.fromJson(String base, Map<String, dynamic> j)
      : code = j['code'] as String,
        common = j['common'] as String,
        scientific = j['scientific'] as String,
        family = j['family'] as String? ?? '',
        suggestedRole = j['suggestedRole'] as String? ?? 'melody',
        recentSightings = j['recentSightings'] as int? ?? 0,
        photoAsset = j['photo'] == null ? null : '$base/${j['photo']['file']}',
        photoCredit = j['photo']?['credit'] as String?,
        photoLicense = j['photo']?['license'] as String?,
        wikipedia = j['photo']?['wikipedia'] as String?,
        status = j['photo']?['status'] as String?,
        units = (j['units'] as List).map((u) => CallUnit.fromJson(base, u as Map<String, dynamic>)).toList(),
        recordings = (j['recordings'] as List).map((r) => Recording.fromJson(r as Map<String, dynamic>)).toList(),
        motif = ((j['motif']?['notes'] as List?) ?? [])
            .map((n) => (n as List).map((v) => (v as num).toDouble()).toList())
            .toList(),
        roleScores = ((j['roleScores'] as Map?) ?? {}).map((k, v) => MapEntry(k as String, (v as num).toDouble()));

  /// Best call unit for a role family: highest role score, then cleanest.
  int bestUnitFor(String family) {
    var best = 0;
    var bestScore = -1.0;
    for (var i = 0; i < units.length; i++) {
      final u = units[i];
      final s = (u.roles[family] ?? 0) + u.snr / 200;
      if (s > bestScore) {
        bestScore = s;
        best = i;
      }
    }
    return best;
  }

  Recording? recordingFor(CallUnit u) {
    for (final r in recordings) {
      if (r.xc == u.xc) return r;
    }
    return null;
  }
}

class Catalog {
  final String region;
  final List<Species> species;
  final Map<String, Species> byCode;
  Catalog(this.region, this.species) : byCode = {for (final s in species) s.code: s};

  static Future<Catalog> load() async {
    const root = 'assets/packs';
    try {
      final index = jsonDecode(await rootBundle.loadString('$root/index.json')) as Map<String, dynamic>;
      final list = <Species>[];
      for (final row in index['species'] as List) {
        final code = (row as Map)['code'] as String;
        final meta = jsonDecode(await rootBundle.loadString('$root/$code/meta.json')) as Map<String, dynamic>;
        list.add(Species.fromJson('$root/$code', meta));
      }
      list.sort((a, b) => b.recentSightings.compareTo(a.recentSightings));
      return Catalog(index['region'] as String? ?? '', list);
    } on FlutterError {
      return Catalog('', []);
    }
  }

  List<Species> search(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return species;
    return species
        .where((b) =>
            b.common.toLowerCase().contains(s) ||
            b.scientific.toLowerCase().contains(s) ||
            b.family.toLowerCase().contains(s))
        .toList();
  }
}

/// How well a bird's best call suits a part, as shown in the instrument picker.
String fitLabel(Species s, String family) {
  final v = s.roleScores[family] ?? 0;
  if (v >= 0.6) return 'Natural fit';
  if (v >= 0.35) return 'Works';
  return 'Experimental';
}

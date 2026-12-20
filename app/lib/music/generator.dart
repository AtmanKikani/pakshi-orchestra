import 'dart:math';

import '../data/catalog.dart';
import 'arranger.dart';
import 'genres.dart';
import 'model.dart';

/// Rule-based sketch and extend engine. This is the fallback named in the
/// architecture; an on-device MIDI model plugs in behind [NoteExtender].
class Theory {
  final Genre g;
  final int root;
  Theory(this.g, this.root);

  /// MIDI note for a scale degree (any integer) with degree 0 at [base].
  int degree(int d, int base) {
    final n = g.scale.length;
    final oct = (d / n).floor();
    final idx = d - oct * n;
    return base + oct * 12 + g.scale[idx];
  }

  int snap(int midi) {
    var best = midi;
    var bestD = 99;
    for (var o = -1; o <= 1; o++) {
      for (final s in g.scale) {
        final pc = ((midi ~/ 12) + o) * 12 + (root + s) % 12;
        final d = (pc - midi).abs();
        if (d < bestD) {
          bestD = d;
          best = pc;
        }
      }
    }
    return best;
  }

  /// A tonic MIDI note in the octave nearest to [center].
  int tonicNear(int center) {
    var t = root;
    while (t + 12 <= center + 6) {
      t += 12;
    }
    return t;
  }
}

/// Where each part sits, then pulled toward the bird's own voice so no call
/// is stretched further than two octaves down or a fifth up.
int laneCenter(Part p, CallUnit u) {
  final want = switch (p) {
    Part.lead || Part.arp => 76,
    Part.pad => 64,
    Part.bass => 43,
    _ => u.rootMidi.round(),
  };
  final lo = u.rootMidi.round() - 24;
  final hi = u.rootMidi.round() + 7;
  return want.clamp(lo, hi);
}

int barsFor8Seconds(int bpm) => (8 * bpm / 240).round().clamp(2, 4);

/// Picks a part for each bird: the strongest bird for each role family wins it,
/// with room for up to three drums, one bass and three melodic parts, so a
/// walk full of singers still gets a rhythm section. Drums split by pitch.
Map<String, String> balanceRoles(List<Species> birds) {
  final out = <String, String>{};
  double score(Species b, String f) => (b.roleScores[f] ?? 0) + (b.suggestedRole == f ? 0.15 : 0);
  // First give each core part to the bird that suits it best, so a walk full
  // of chatterers still gets a lead, a beat and (with enough birds) a bass.
  final core = ['melody', if (birds.length >= 3) 'percussion', if (birds.length >= 4) 'bass'];
  for (final f in core) {
    final free = birds.where((b) => !out.containsKey(b.code)).toList();
    if (free.isEmpty) break;
    free.sort((x, y) => score(y, f).compareTo(score(x, f)));
    if (score(free.first, f) >= 0.1) out[free.first.code] = f;
  }
  final cap = {
    'percussion': birds.length >= 6 ? 3 : (birds.length >= 4 ? 2 : 1),
    'bass': 1,
    'melody': 3,
    'texture': 99,
  };
  for (final f in out.values) {
    cap[f] = cap[f]! - 1;
  }
  final pairs = [
    for (final b in birds)
      for (final f in roleFamilies) (b, f, score(b, f)),
  ]..sort((x, y) => y.$3.compareTo(x.$3));
  for (final (b, f, sc) in pairs) {
    if (out.containsKey(b.code) || cap[f]! <= 0 || sc < 0.12) continue;
    out[b.code] = f;
    cap[f] = cap[f]! - 1;
  }
  for (final b in birds) {
    out.putIfAbsent(b.code, () => 'texture');
  }
  return out;
}

List<Lane> assignParts(List<Species> birds) {
  final lanes = <Lane>[];
  final roles = balanceRoles(birds);
  final perc = birds.where((b) => roles[b.code] == 'percussion').toList()
    ..sort(
      (a, b) => a.units[a.bestUnitFor('percussion')].rootHz.compareTo(b.units[b.bestUnitFor('percussion')].rootHz),
    );
  final drumParts = switch (perc.length) {
    0 => <Part>[],
    1 => [Part.kick],
    2 => [Part.kick, Part.hat],
    _ => [Part.kick, Part.snare, Part.hat],
  };
  var melodic = 0;
  for (final b in birds) {
    final role = roles[b.code]!;
    final part = switch (role) {
      'percussion' => drumParts[perc.indexOf(b)],
      'bass' => Part.bass,
      'melody' => [Part.lead, Part.arp, Part.pad][min(melodic++, 2)],
      _ => Part.texture,
    };
    lanes.add(Lane(speciesCode: b.code, unit: b.bestUnitFor(part.family), part: part));
  }
  // Spread lanes across the stereo field, lead and bass centred.
  var side = -1.0;
  for (final l in lanes) {
    if (l.part == Part.lead || l.part == Part.bass || l.part == Part.kick) continue;
    l.pan = side * (0.25 + 0.1 * (lanes.indexOf(l) % 3));
    side = -side;
  }
  return lanes;
}

class SketchGenerator {
  final Catalog catalog;
  SketchGenerator(this.catalog);

  Project newSketch(List<Species> birds, Genre g, {String title = 'Morning chorus', int seed = 1}) {
    final p = Project(
      title: title,
      genre: g.id,
      root: g.root,
      bpm: g.bpm,
      bars: sketchForm(g.bpm).first.bars,
      seed: seed,
      lanes: assignParts(birds),
    );
    fill(p);
    return p;
  }

  /// Rewrites every lane's notes for the project's genre, key and parts.
  void fill(Project p) => Arranger(catalog).arrange(p, sketchForm(p.bpm));
}

abstract class NoteExtender {
  Project extend(Project sketch, {required int seconds, required double wildness, required int seed});
}

/// Grows the sketch into a song: intro, verses (A) and choruses (B) on a
/// second progression, and an outro, all arranged together. Versions differ
/// by seed; [wildness] sets how much the later phrases are ornamented.
class RuleExtender implements NoteExtender {
  final Catalog catalog;
  RuleExtender(this.catalog);

  @override
  Project extend(Project sketch, {required int seconds, required double wildness, required int seed}) {
    final bars = (seconds * sketch.bpm / 240).round();
    final p = sketch.copy()
      ..id = null
      ..seed = seed
      ..status = 'extended';
    Arranger(catalog).arrange(p, pieceForm(bars), wildness: wildness);
    return p;
  }
}

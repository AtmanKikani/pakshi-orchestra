import 'dart:math';

import '../data/catalog.dart';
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
      bars: barsFor8Seconds(g.bpm),
      seed: seed,
      lanes: assignParts(birds),
    );
    fill(p);
    return p;
  }

  /// Rewrites every lane's notes for the project's genre, key and parts.
  void fill(Project p) {
    final g = genreById(p.genre);
    final th = Theory(g, p.root);
    final rng = Random(p.seed);
    for (final l in p.lanes) {
      final sp = catalog.byCode[l.speciesCode];
      if (sp == null || sp.units.isEmpty) continue;
      l.unit = l.unit.clamp(0, sp.units.length - 1);
      l.notes = partNotes(l.part, sp, sp.units[l.unit], th, p.bars, rng);
    }
  }

  List<Note> partNotes(Part part, Species sp, CallUnit u, Theory th, int bars, Random rng) {
    final g = th.g;
    final notes = <Note>[];
    final center = laneCenter(part, u);
    final root = u.rootMidi.round();
    List<Note> drums(String pat, int offset, double v) {
      final out = <Note>[];
      for (var b = 0; b < bars; b++) {
        for (var s = 0; s < 16; s++) {
          final c = pat[s];
          var hit = c == 'x' || c == 'o';
          if (part == Part.hat && rng.nextDouble() < 0.1) hit = !hit;
          if (!hit) continue;
          final vel = (c == 'o' ? v * 0.5 : v) * (0.85 + rng.nextDouble() * 0.15);
          out.add(Note(b * 16 + s, part == Part.hat ? 1 : 2, root + offset, vel));
        }
      }
      return out;
    }

    switch (part) {
      case Part.kick:
        return drums(g.kick, -19, 0.95);
      case Part.snare:
        return drums(g.snare, -5, 0.85);
      case Part.hat:
        return _ratchet(drums(g.hat, 0, 0.6), g, rng);
      case Part.bass:
        final base = th.tonicNear(center);
        for (var b = 0; b < bars; b++) {
          final deg = g.chords[b % g.chords.length];
          final n = th.degree(deg, base);
          if (g.drone) {
            notes.add(Note(b * 16, 8, base, 0.8));
            notes.add(Note(b * 16 + 8, 8, base + 7, 0.7));
          } else {
            notes.add(Note(b * 16, 6, n, 0.9));
            notes.add(Note(b * 16 + 8, 4, n, 0.75));
            if (rng.nextDouble() < 0.5) notes.add(Note(b * 16 + 14, 2, th.degree(deg + 4, base), 0.6));
          }
        }
        return notes;
      case Part.lead:
        return _ratchet(_leadFromMotif(sp, th, center, bars, rng), g, rng);
      case Part.arp:
        final base = th.tonicNear(center);
        final rate = g.bpm > 100 ? 2 : 1;
        for (var b = 0; b < bars; b++) {
          final deg = g.chords[b % g.chords.length];
          final tones = [deg, deg + 2, deg + 4, deg + 7];
          var k = 0;
          for (var s = 0; s < 16; s += rate) {
            if (rng.nextDouble() < 0.2) continue;
            final up = (s ~/ 8) % 2 == 0;
            final t = tones[up ? k % 4 : 3 - k % 4];
            notes.add(Note(b * 16 + s, rate, th.degree(t, base), 0.55 + 0.2 * rng.nextDouble()));
            k++;
          }
        }
        return notes;
      case Part.pad:
        final base = th.tonicNear(center - 5);
        for (var b = 0; b < bars; b++) {
          final deg = g.chords[b % g.chords.length];
          for (var s = 0; s < 16; s += 4) {
            notes.add(Note(b * 16 + s, 4, th.degree(deg, base), 0.42));
            notes.add(Note(b * 16 + s + 2, 4, th.degree(deg + 2, base), 0.34));
          }
        }
        return notes;
      case Part.texture:
        for (var b = 0; b < bars; b++) {
          final hits = 1 + rng.nextInt(2);
          for (var i = 0; i < hits; i++) {
            notes.add(Note(b * 16 + rng.nextInt(16), 8, root, 0.45 + rng.nextDouble() * 0.2));
          }
        }
        return notes;
    }
  }

  /// The bird's own phrase, quantised to the grid and snapped to the scale,
  /// stated in bar 1 and answered on the chord of each following bar.
  List<Note> _leadFromMotif(Species sp, Theory th, int center, int bars, Random rng) {
    final g = th.g;
    var phrase = <Note>[];
    final m = sp.motif.where((n) => n.length >= 3).toList()..sort((a, b) => a[0].compareTo(b[0]));
    if (m.length >= 3) {
      final t0 = m.first[0];
      final pitches = m.map((n) => n[2]).toList()..sort();
      final median = pitches[pitches.length ~/ 2];
      final shift = ((center - median) / 12).round() * 12;
      final stepSec = 60 / g.bpm / 4;
      for (final n in m) {
        final s = ((n[0] - t0) / stepSec).round();
        if (s < 0) continue;
        if (s >= 16) break;
        final len = max(1, min(4, (n[1] / stepSec).round()));
        final midi = th.snap((n[2] + shift).round());
        if (phrase.isNotEmpty && s - phrase.last.step < 2) continue; // keep the phrase singable, not a trill
        phrase.add(Note(s, len, midi, (0.6 + 0.4 * (n.length > 3 ? n[3] : 0.8)).clamp(0.3, 1.0)));
      }
    }
    if (phrase.length < 3) {
      final base = th.tonicNear(center);
      var d = 0;
      for (final s in const [0, 3, 6, 10, 12]) {
        phrase.add(Note(s, 2, th.degree(d, base), 0.8));
        d += rng.nextInt(5) - 2;
      }
    }
    final out = <Note>[];
    for (var b = 0; b < bars; b++) {
      final deg = g.chords[b % g.chords.length];
      final shiftDeg = b == 0 ? 0 : deg;
      for (final n in phrase) {
        final midi = shiftDeg == 0 ? n.midi : th.snap(_degreeShift(th, n.midi, shiftDeg));
        out.add(Note(b * 16 + n.step, n.len, midi, n.vel));
      }
    }
    return out;
  }

  int _degreeShift(Theory th, int midi, int deg) {
    final idx = th.g.scale.indexOf(((midi - th.root) % 12 + 12) % 12);
    if (idx < 0) return midi;
    final base = midi - th.g.scale[idx];
    return th.degree(idx + deg, base);
  }

  List<Note> _ratchet(List<Note> notes, Genre g, Random rng) {
    if (g.ratchet == 0) return notes;
    final out = <Note>[];
    for (final n in notes) {
      if (n.len >= 2 && rng.nextDouble() < g.ratchet) {
        for (var i = 0; i < n.len; i++) {
          out.add(Note(n.step + i, 1, n.midi, n.vel * (1 - i * 0.15)));
        }
      } else {
        out.add(n);
      }
    }
    return out;
  }
}

/// Grows a sketch into a full piece. [RuleExtender] is the offline fallback;
/// a model-backed extender can replace it behind the same interface.
abstract class NoteExtender {
  Project extend(Project sketch, {required int seconds, required double wildness, required int seed});
}

class RuleExtender implements NoteExtender {
  final Catalog catalog;
  RuleExtender(this.catalog);

  @override
  Project extend(Project sketch, {required int seconds, required double wildness, required int seed}) {
    final g = genreById(sketch.genre);
    final th = Theory(g, sketch.root);
    final rng = Random(seed);
    var bars = (seconds * sketch.bpm / 240).round();
    bars = max(8, (bars / 4).round() * 4);
    final sec = bars ~/ 4; // Dawn, Chorus, Call + answer, Dusk
    final p = sketch.copy()
      ..id = null
      ..bars = bars
      ..seed = seed
      ..status = 'extended';
    final melodic = p.lanes.where((l) => l.part == Part.lead || l.part == Part.arp).toList();
    for (var li = 0; li < p.lanes.length; li++) {
      final src = sketch.lanes[li];
      final lane = p.lanes[li];
      final out = <Note>[];
      for (var b = 0; b < bars; b++) {
        final section = min(3, b ~/ sec);
        final pos = (b % sec) / sec; // 0..1 through the section
        final family = lane.part.family;
        // Section rules
        if (section == 0 && (family == 'percussion' && lane.part != Part.hat || lane.part == Part.bass) && pos < 0.5) {
          continue; // dawn opens with birds and pads only
        }
        if (section == 0 && lane.part == Part.hat && pos < 0.25) continue;
        if (section == 2 && melodic.length >= 2 && melodic.contains(lane)) {
          if (b % 2 != melodic.indexOf(lane) % 2) continue; // call and answer
        } else if (section == 2 && melodic.length == 1 && lane == melodic.first && b % 2 == 1) {
          // a lone lead answers itself a third higher
          _copyBar(src, sketch, b, out, rng, wildness, th, transpose: 2);
          continue;
        }
        if (section == 3 && family == 'percussion' && pos > 0.5) continue;
        double gain = 1;
        if (section == 0) gain = 0.55 + 0.45 * pos;
        if (section == 3) gain = 1 - 0.7 * pos;
        _copyBar(src, sketch, b, out, rng, section == 1 ? wildness * 0.6 : wildness, th, gain: gain);
      }
      lane.notes = out;
    }
    return p;
  }

  void _copyBar(
    Lane src,
    Project sketch,
    int bar,
    List<Note> out,
    Random rng,
    double wild,
    Theory th, {
    double gain = 1,
    int transpose = 0,
  }) {
    final srcBar = bar % sketch.bars;
    final tonal = !src.part.raw && src.part.family != 'percussion';
    for (final n in src.notes) {
      if (n.step ~/ 16 != srcBar) continue;
      if (rng.nextDouble() < wild * 0.25) continue; // drop
      var midi = n.midi;
      if (tonal) {
        if (transpose != 0) midi = th.snap(midi + transpose * 2);
        if (rng.nextDouble() < wild * 0.5) midi = th.snap(midi + (rng.nextBool() ? 2 : -2) * (1 + rng.nextInt(2)));
      }
      var step = bar * 16 + n.step % 16;
      out.add(Note(step, n.len, midi, (n.vel * gain).clamp(0.05, 1.0)));
      if (tonal && rng.nextDouble() < wild * 0.3 && n.step % 16 + n.len < 15) {
        step += n.len;
        out.add(Note(step, 1, th.snap(midi + (rng.nextBool() ? 1 : -1) * 2), n.vel * gain * 0.7));
      }
    }
  }
}

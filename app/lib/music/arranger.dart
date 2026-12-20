import 'dart:math';

import '../data/catalog.dart';
import 'genres.dart';
import 'model.dart';

/// Arranger: writes every lane against one shared plan, so the birds sound
/// like a band rather than separate loops.
///
/// * One chord per bar from the genre's progression; a second progression for
///   B sections. Every part reads the same chords.
/// * The lead's phrase comes from the bird's own call: its rhythm and the
///   direction of its pitch moves, re-sung on chord tones (strong beats) and
///   scale steps (weak beats) inside the bird's comfortable range.
/// * Phrases are two bars and repeat in an A A' A A'' shape; A' ends on the
///   fifth (a question), A'' on the tonic (the answer).
/// * A second melodic bird answers in the lead's gaps (call and answer); pads
///   hold voice-led chords; bass plays roots with approach notes; drums keep
///   the genre's groove and fill at the end of every fourth bar.
/// * Variation is planned, not random: [wildness] decides how many ornaments
///   and rhythmic pushes the later phrases get.
class Section {
  final String name; // intro, A, B, outro
  final int bars;
  const Section(this.name, this.bars);
}

class Arranger {
  final Catalog catalog;
  Arranger(this.catalog);

  void arrange(Project p, List<Section> form, {double wildness = 0.3}) {
    final g = genreById(p.genre);
    final h = _Harmony(g, p.root);
    // bar -> (section, bar within section)
    final plan = <(Section, int, int)>[]; // section, index within section, section number
    var sn = 0;
    for (final s in form) {
      for (var b = 0; b < s.bars; b++) {
        plan.add((s, b, sn));
      }
      sn++;
    }
    p.bars = plan.length;
    final chords = [
      for (final (s, b, _) in plan) s.name == 'B' ? h.bChords[b % h.bChords.length] : g.chords[b % g.chords.length],
    ];
    final leads = p.lanes.where((l) => l.part == Part.lead).toList();
    final arps = p.lanes.where((l) => l.part == Part.arp).toList();
    // with no lead, the first melodic bird leads
    if (leads.isEmpty && arps.isNotEmpty) leads.add(arps.removeAt(0));
    final rng = Random(p.seed);
    final leadPhrases = <Lane, List<Note>>{};

    for (final lane in p.lanes) {
      final sp = catalog.byCode[lane.speciesCode];
      if (sp == null || sp.units.isEmpty) continue;
      lane.unit = lane.unit.clamp(0, sp.units.length - 1);
      final u = sp.units[lane.unit];
      final notes = <Note>[];
      final r = Random(p.seed * 31 + p.lanes.indexOf(lane));
      if (leads.contains(lane)) {
        final idx = leads.indexOf(lane);
        final phrase = _Phrase.fromMotif(sp, g, r);
        final center = _center(Part.lead, u);
        for (var bar = 0; bar < plan.length; bar += 2) {
          final (s, b, _) = plan[bar];
          if (s.name == 'intro' && b < s.bars - 2) continue; // let the intro breathe
          // two lead birds take turns, phrase by phrase
          if (leads.length > 1 && (bar ~/ 2) % leads.length != idx) continue;
          final phraseNo = (b ~/ 2) % 4; // A A' A A''
          final ending = phraseNo == 1 ? 4 : 0; // A' asks (ends on the fifth), others answer
          final varied = phraseNo >= 2 || s.name == 'B';
          final out = phrase.sing(
            h,
            chords,
            bar,
            min(2, plan.length - bar),
            center,
            ending: ending,
            ornament: varied ? wildness : 0,
            lift: s.name == 'B' ? 2 : 0,
            rng: r,
          );
          final gain = _sectionGain(s, b);
          for (final n in out) {
            n.vel = (n.vel * gain).clamp(0.1, 1.0);
          }
          notes.addAll(out);
        }
        leadPhrases[lane] = notes;
      } else if (lane.part == Part.arp) {
        // answers in the gaps the leads leave
        final busy = List<bool>.filled(plan.length * 16, false);
        for (final ln in leadPhrases.values.expand((e) => e)) {
          for (var s = ln.step; s < min(busy.length, ln.step + ln.len + 1); s++) {
            busy[s] = true;
          }
        }
        final center = _center(Part.arp, u);
        final rate = g.bpm >= 100 ? 2 : (g.id == 'ambient' || g.id == 'cinematic' ? 4 : 2);
        for (var bar = 0; bar < plan.length; bar++) {
          final (s, b, _) = plan[bar];
          if (s.name == 'intro') continue;
          final tones = h.chordTones(chords[bar], center);
          var k = 0;
          for (var st = 0; st < 16; st += rate) {
            final step = bar * 16 + st;
            final free = !busy[step] && (step + 1 >= busy.length || !busy[step + 1]);
            if (!free && leadPhrases.isNotEmpty) continue;
            final up = (bar + st ~/ 8).isEven;
            final t = tones[up ? k % tones.length : tones.length - 1 - k % tones.length];
            notes.add(Note(step, rate, t, (0.5 + (st % 8 == 0 ? 0.15 : 0)) * _sectionGain(s, b)));
            k++;
          }
        }
      } else if (lane.part == Part.pad) {
        final center = _center(Part.pad, u);
        List<int>? prev;
        for (var bar = 0; bar < plan.length; bar++) {
          final (s, b, _) = plan[bar];
          final voicing = h.voiceLead(chords[bar], center, prev);
          prev = voicing;
          final gain = 0.42 * _sectionGain(s, b);
          if (lane.isBird) {
            // a short call can't hold a chord, so it re-sings it softly every beat
            for (var st = 0; st < 16; st += 4) {
              notes.add(Note(bar * 16 + st, 4, voicing[0], gain));
              notes.add(Note(bar * 16 + st + 2, 4, voicing[1], gain * 0.8));
            }
          } else {
            for (final (i, m) in voicing.take(3).indexed) {
              notes.add(Note(bar * 16, 16, m, gain * (i == 0 ? 1 : 0.8)));
            }
          }
        }
      } else if (lane.part == Part.bass) {
        final center = _center(Part.bass, u);
        for (var bar = 0; bar < plan.length; bar++) {
          final (s, b, _) = plan[bar];
          if (s.name == 'intro' || (s.name == 'outro' && b >= s.bars - 1)) continue;
          final rootN = h.chordRoot(chords[bar], center);
          final gain = _sectionGain(s, b);
          if (g.drone) {
            notes.add(Note(bar * 16, 8, h.tonicNear(center), 0.8 * gain));
            notes.add(Note(bar * 16 + 8, 8, h.tonicNear(center) + 7, 0.7 * gain));
            continue;
          }
          if (g.id == 'house') {
            for (var st = 2; st < 16; st += 4) {
              notes.add(Note(bar * 16 + st, 2, rootN + (st == 10 ? 12 : 0), 0.85 * gain));
            }
          } else {
            notes.add(Note(bar * 16, 6, rootN, 0.95 * gain));
            notes.add(Note(bar * 16 + 8, 4, h.fifthAbove(chords[bar], rootN), 0.75 * gain));
          }
          // approach the next chord from a step away
          if (bar + 1 < plan.length && chords[bar + 1] != chords[bar]) {
            final next = h.chordRoot(chords[bar + 1], center);
            notes.add(Note(bar * 16 + 14, 2, h.stepToward(next, rootN), 0.6 * gain));
          }
        }
      } else if (lane.part == Part.kick || lane.part == Part.snare || lane.part == Part.hat) {
        final pat = switch (lane.part) {
          Part.kick => g.kick,
          Part.snare => g.snare,
          _ => g.hat,
        };
        final off = switch (lane.part) {
          Part.kick => -19,
          Part.snare => -5,
          _ => 0,
        };
        final root = u.rootMidi.round();
        for (var bar = 0; bar < plan.length; bar++) {
          final (s, b, _) = plan[bar];
          if (s.name == 'intro' && (lane.part != Part.hat || b < s.bars - 2)) continue;
          if (s.name == 'outro' && b >= s.bars - 2 && lane.part != Part.hat) continue;
          final fill = b % 4 == 3 && s.name != 'outro';
          for (var st = 0; st < 16; st++) {
            var c = pat[st];
            if (fill && st >= 12) {
              if (lane.part == Part.snare && st.isEven) c = 'x';
              if (lane.part == Part.kick && st >= 14) c = '.';
            }
            if (c != 'x' && c != 'o') continue;
            var vel = c == 'o' ? 0.45 : (st % 4 == 0 ? 0.95 : 0.8);
            if (lane.part == Part.hat) vel *= st % 4 == 2 ? 1.0 : 0.75;
            notes.add(Note(bar * 16 + st, lane.part == Part.hat ? 1 : 2, root + off, vel * _sectionGain(s, b)));
          }
        }
        if (g.ratchet > 0 && lane.part == Part.hat) {
          notes
            ..clear()
            ..addAll(_ratchetHat(plan.length, pat, root, g.ratchet, rng));
        }
      } else {
        // texture: a raw call to open each section and then every four bars, off the beat
        final root = u.rootMidi.round();
        for (var bar = 0; bar < plan.length; bar++) {
          final (s, b, _) = plan[bar];
          if (b % 4 != 0) continue;
          notes.add(Note(bar * 16 + (b == 0 ? 0 : 6), 8, root, (s.name == 'intro' ? 0.6 : 0.45)));
        }
      }
      lane.notes = notes;
    }
  }

  static double _sectionGain(Section s, int b) => switch (s.name) {
    'intro' => 0.6 + 0.4 * (b + 1) / s.bars,
    'outro' => 1 - 0.6 * b / s.bars,
    'B' => 1.0,
    _ => 0.9,
  };

  static List<Note> _ratchetHat(int bars, String pat, int midi, double chance, Random rng) {
    final out = <Note>[];
    for (var bar = 0; bar < bars; bar++) {
      for (var st = 0; st < 16; st++) {
        if (pat[st] != 'x' && pat[st] != 'o') continue;
        out.add(Note(bar * 16 + st, 1, midi, st % 4 == 0 ? 0.8 : 0.6));
        // a stutter on the last beat of every other bar
        if (bar.isOdd && st >= 12 && rng.nextDouble() < chance * 2) out.add(Note(bar * 16 + st, 1, midi, 0.5));
      }
    }
    return out;
  }

  /// Register for a part, pulled toward the bird's own voice.
  static int _center(Part p, CallUnit u) {
    final want = switch (p) {
      Part.lead || Part.arp => 76,
      Part.pad => 62,
      Part.bass => 43,
      _ => u.rootMidi.round(),
    };
    return want.clamp(u.rootMidi.round() - 24, u.rootMidi.round() + 7);
  }
}

/// Song forms. A sketch is one phrase pair; a full piece is intro, verses,
/// choruses and an outro sized to the requested length.
List<Section> sketchForm(int bpm) => [Section('A', bpm >= 96 ? 4 : 2)];

List<Section> pieceForm(int bars) {
  bars = max(8, (bars / 4).round() * 4);
  if (bars <= 12) return [const Section('intro', 4), Section('A', bars - 4)];
  final out = <Section>[const Section('intro', 4)];
  var left = bars - 8;
  var b = false;
  while (left > 0) {
    final n = min(8, left);
    out.add(Section(b ? 'B' : 'A', n));
    left -= n;
    b = !b;
  }
  out.add(const Section('outro', 4));
  return out;
}

class _Harmony {
  final Genre g;
  final int root;
  late final List<int> bChords;
  _Harmony(this.g, this.root) {
    final n = g.scale.length;
    // B sections lean to the other side of the key: IV-V-vi-V in major terms
    bChords = g.drone ? const [0, 3, 0, 4] : [3 % n, 4 % n, 5 % n, 4 % n];
  }

  int degree(int d, int base) {
    final n = g.scale.length;
    final oct = (d / n).floor();
    return base + oct * 12 + g.scale[d - oct * n];
  }

  int tonicNear(int center) {
    var t = root;
    while (t + 12 <= center + 6) {
      t += 12;
    }
    return t;
  }

  int _base(int center) => tonicNear(center) - 12;

  /// Chord tones (degrees d, d+2, d+4) in the two octaves around [center].
  List<int> chordTones(int d, int center) {
    final base = _base(center);
    final out = <int>[];
    for (var o = 0; o < 3; o++) {
      for (final k in [0, 2, 4]) {
        final m = degree(d + k, base) + 12 * o;
        if ((m - center).abs() <= 9) out.add(m);
      }
    }
    out.sort();
    return out.isEmpty ? [center] : out;
  }

  int chordRoot(int d, int center) {
    final tones = [for (var o = -1; o <= 2; o++) degree(d, _base(center)) + 12 * o];
    tones.sort((a, b) => (a - center).abs().compareTo((b - center).abs()));
    return tones.first;
  }

  int fifthAbove(int d, int rootN) => degree(d + 4, rootN - g.scale[_idx(rootN)]);

  int _idx(int m) {
    final i = g.scale.indexOf(((m - root) % 12 + 12) % 12);
    return i < 0 ? 0 : i;
  }

  int stepToward(int target, int from) {
    final up = target > from;
    final idx = g.scale.indexOf(((target - root) % 12 + 12) % 12);
    if (idx < 0) return target + (up ? -1 : 1);
    final base = target - g.scale[idx];
    return degree(idx + (up ? -1 : 1), base);
  }

  /// Three chord tones voiced as close as possible to the previous chord.
  List<int> voiceLead(int d, int center, List<int>? prev) {
    final tones = chordTones(d, center);
    if (prev == null || tones.length < 3) return tones.take(3).toList();
    List<int>? best;
    var bestCost = 1 << 30;
    for (var i = 0; i + 2 < tones.length; i++) {
      final v = tones.sublist(i, i + 3);
      var cost = 0;
      for (var k = 0; k < 3; k++) {
        cost += (v[k] - prev[min(k, prev.length - 1)]).abs();
      }
      if (cost < bestCost) {
        bestCost = cost;
        best = v;
      }
    }
    return best!;
  }

  bool isChordTone(int m, int d) {
    final pc = ((m - root) % 12 + 12) % 12;
    for (final k in [0, 2, 4]) {
      final n = g.scale.length;
      if (g.scale[(d + k) % n] == pc) return true;
    }
    return false;
  }

  /// Nearest chord tone to [m].
  int snapChord(int m, int d) {
    for (var off = 0; off <= 6; off++) {
      if (isChordTone(m - off, d)) return m - off;
      if (isChordTone(m + off, d)) return m + off;
    }
    return m;
  }

  int snapScale(int m) {
    for (var off = 0; off <= 2; off++) {
      if (g.scale.contains(((m - off - root) % 12 + 12) % 12)) return m - off;
      if (g.scale.contains(((m + off - root) % 12 + 12) % 12)) return m + off;
    }
    return m;
  }

  /// Move [steps] scale steps from [m].
  int moveScale(int m, int steps) {
    var x = snapScale(m);
    final dir = steps.sign;
    for (var i = 0; i < steps.abs(); i++) {
      x += dir;
      while (!g.scale.contains(((x - root) % 12 + 12) % 12)) {
        x += dir;
      }
    }
    return x;
  }
}

/// A two-bar melodic idea taken from a bird's call: when it sings (rhythm)
/// and which way it moves (contour), not its exact pitches.
class _Phrase {
  final List<int> onsets; // steps within two bars
  final List<int> moves; // scale steps between consecutive notes
  _Phrase(this.onsets, this.moves);

  factory _Phrase.fromMotif(Species sp, Genre g, Random r) {
    final m = sp.motif.where((n) => n.length >= 3).toList()..sort((a, b) => a[0].compareTo(b[0]));
    final stepSec = 60 / g.bpm / 4;
    final onsets = <int>[];
    final pitches = <double>[];
    if (m.length >= 3) {
      final t0 = m.first[0];
      for (final n in m) {
        // quantise to eighths so the phrase sits in the groove
        final s = (((n[0] - t0) / stepSec) / 2).round() * 2;
        if (s >= 30) break;
        if (onsets.isNotEmpty && s - onsets.last < 2) continue;
        onsets.add(s);
        pitches.add(n[2]);
      }
    }
    if (onsets.length < 3) {
      // the call is too short or too noisy for a phrase: a simple question-and-answer rhythm
      const templates = [
        [0, 4, 6, 8, 16, 20, 22, 24],
        [0, 3, 6, 10, 16, 19, 22],
        [0, 2, 4, 8, 12, 16, 18, 20, 24],
      ];
      onsets
        ..clear()
        ..addAll(templates[r.nextInt(templates.length)]);
      pitches
        ..clear()
        ..addAll([for (var i = 0; i < onsets.length; i++) (i.isEven ? 0.0 : 2.0) + (i ~/ 3)]);
    }
    // a lone burst in the first bar gets answered in the second
    if (onsets.last < 16) {
      final n = onsets.length;
      for (var i = 0; i < n && onsets[i] + 16 < 30; i++) {
        onsets.add(onsets[i] + 16);
        pitches.add(pitches[i] - (i == n - 1 ? 2 : 0));
      }
    }
    final moves = <int>[0];
    for (var i = 1; i < pitches.length; i++) {
      final semis = pitches[i] - pitches[i - 1];
      moves.add(semis.abs() < 0.8 ? 0 : semis.sign.toInt() * min(3, max(1, (semis.abs() / 2).round())));
    }
    return _Phrase(onsets, moves);
  }

  /// Sings the phrase over [bars] bars from [startBar]: strong beats land on
  /// chord tones, the rest move by scale step; the last note lands on the
  /// tonic ([ending] 0) or the fifth ([ending] 4).
  List<Note> sing(
    _Harmony h,
    List<int> chords,
    int startBar,
    int bars,
    int center, {
    int ending = 0,
    double ornament = 0,
    int lift = 0,
    required Random rng,
  }) {
    final out = <Note>[];
    final lastStep = bars * 16;
    final ons = onsets.where((s) => s < lastStep).toList();
    if (ons.isEmpty) return out;
    var pitch = h.snapChord(center + (lift > 0 ? 3 : 0), chords[startBar]);
    for (var i = 0; i < ons.length; i++) {
      final step = ons[i];
      final bar = startBar + step ~/ 16;
      final chord = chords[min(bar, chords.length - 1)];
      if (i > 0) pitch = h.moveScale(pitch, moves[min(i, moves.length - 1)]);
      // keep inside a tenth around the centre
      while (pitch > center + 9) {
        pitch = h.moveScale(pitch, -4);
      }
      while (pitch < center - 9) {
        pitch = h.moveScale(pitch, 4);
      }
      final strong = step % 8 == 0;
      if (strong) pitch = h.snapChord(pitch, chord);
      final last = i == ons.length - 1;
      if (last) {
        final target = ending == 4 ? h.degree(4, h.tonicNear(center) - 12) : h.tonicNear(center);
        final options = [target - 12, target, target + 12]
          ..sort((a, b) => (a - pitch).abs().compareTo((b - pitch).abs()));
        pitch = options.first;
      }
      final next = last ? lastStep : ons[i + 1];
      final len = max(1, min(last ? 6 : 4, next - step));
      var push = 0;
      if (ornament > 0 && !strong && rng.nextDouble() < ornament * 0.4 && step > 0) push = -1; // anticipate
      out.add(Note(startBar * 16 + step + push, len, pitch, strong ? 0.9 : 0.75));
      // a passing note between distant notes, more of them the wilder it is
      if (ornament > 0 && !last && next - step >= 4 && rng.nextDouble() < ornament) {
        final nextGuess = h.moveScale(pitch, moves[min(i + 1, moves.length - 1)]);
        if ((nextGuess - pitch).abs() >= 3) {
          out.add(Note(startBar * 16 + next - 1, 1, h.moveScale(pitch, (nextGuess - pitch).sign), 0.6));
          out[out.length - 2].len = max(1, next - 1 - step);
        }
      }
    }
    return out;
  }
}

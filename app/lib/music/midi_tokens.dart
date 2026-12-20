import 'genres.dart';
import 'model.dart';

List<int> genreScale(Project p) => genreById(p.genre).scale;

/// The event vocabulary of SkyTNT's midi-model, tokenizer v2 (tv2o).
/// Each event is one row of [maxTokenSeq] ids: event type, then its parameters.
class MidiVocab {
  static const pad = 0, bos = 1, eos = 2;
  static const events = {
    'note': ['time1', 'time2', 'track', 'channel', 'pitch', 'velocity', 'duration'],
    'patch_change': ['time1', 'time2', 'track', 'channel', 'patch'],
    'control_change': ['time1', 'time2', 'track', 'channel', 'controller', 'value'],
    'set_tempo': ['time1', 'time2', 'track', 'bpm'],
    'time_signature': ['time1', 'time2', 'track', 'nn', 'dd'],
    'key_signature': ['time1', 'time2', 'track', 'sf', 'mi'],
  };
  static const sizes = {
    'time1': 128,
    'time2': 16,
    'duration': 2048,
    'track': 128,
    'channel': 16,
    'pitch': 128,
    'velocity': 128,
    'patch': 128,
    'controller': 128,
    'value': 128,
    'bpm': 384,
    'nn': 16,
    'dd': 4,
    'sf': 15,
    'mi': 2,
  };
  static const maxTokenSeq = 8;
  static final Map<String, int> eventId = {for (final (i, e) in events.keys.indexed) e: 3 + i};
  static final Map<int, String> idEvent = {for (final e in eventId.entries) e.value: e.key};
  static final Map<String, int> paramBase = () {
    var next = 3 + events.length;
    final m = <String, int>{};
    for (final e in sizes.entries) {
      m[e.key] = next;
      next += e.value;
    }
    return m;
  }();
  static final int vocabSize = paramBase.entries.map((e) => e.value + sizes[e.key]!).reduce((a, b) => a > b ? a : b);

  static List<int> row(String event, List<int> params) {
    final names = events[event]!;
    final out = [eventId[event]!];
    for (var i = 0; i < names.length; i++) {
      final v = params[i].clamp(0, sizes[names[i]]! - 1);
      out.add(paramBase[names[i]]! + v);
    }
    while (out.length < maxTokenSeq) {
      out.add(pad);
    }
    return out;
  }

  /// [event, params...] or null for padding / unknown rows.
  static (String, List<int>)? decode(List<int> row) {
    final e = idEvent[row[0]];
    if (e == null) return null;
    final names = events[e]!;
    if (row.length <= names.length) return null;
    final params = <int>[];
    for (var i = 0; i < names.length; i++) {
      final v = row[i + 1] - paramBase[names[i]]!;
      if (v < 0 || v >= sizes[names[i]]!) return null;
      params.add(v);
    }
    return (e, params);
  }
}

/// A note in model time: 16 ticks per beat (a 16th note is 4 ticks).
class ModelNote {
  final int tick, channel, pitch, velocity, duration;
  ModelNote(this.tick, this.channel, this.pitch, this.velocity, this.duration);
}

/// General MIDI drum notes for our drum parts.
const drumNote = {Part.kick: 36, Part.snare: 38, Part.hat: 42};

/// Channel for each lane: melodic lanes 0, 1, 2… (skipping 9), drums on 9.
Map<int, int> laneChannels(Project p) {
  final out = <int, int>{};
  var ch = 0;
  for (var i = 0; i < p.lanes.length; i++) {
    if (drumNote.containsKey(p.lanes[i].part)) {
      out[i] = 9;
      continue;
    }
    out[i] = ch;
    ch = ch + 1 == 9 ? 10 : ch + 1;
  }
  return out;
}

/// Encodes a project as a model prompt: setup events, then every note of the
/// chosen lanes in time order (ties by track), as the tv2o tokenizer does.
List<List<int>> encodeProject(Project p, {required Set<int> lanes, required Map<int, int> programs}) {
  final ch = laneChannels(p);
  // tracks number from 1 in channel order, like the tokenizer's remap
  // one track per lane, numbered from 1 in channel order (drum lanes share channel 10)
  final ordered = lanes.toList()..sort((a, b) => ch[a] != ch[b] ? ch[a]! - ch[b]! : a - b);
  final trackOf = {for (final (k, i) in ordered.indexed) i: k + 1};
  final scale = genreScale(p);
  final major = scale.contains(3) && !scale.contains(4) ? (p.root + 3) % 12 : p.root;
  final sf = _keyToSf(major);
  // (beat, tick within beat, track, type order) as the reference tokenizer sorts them
  final evs = <(int, int, int, int, String, List<int>)>[
    (0, 0, 0, 0, 'time_signature', [3, 1]),
    (0, 0, 0, 2, 'set_tempo', [p.bpm.clamp(1, 383)]),
  ];
  final patched = <int>{};
  for (final i in ordered) {
    final c = ch[i]!;
    evs.add((0, 0, trackOf[i]!, 1, 'key_signature', [(c == 9 ? 0 : sf) + 7, 0]));
    if (patched.add(c)) evs.add((0, 0, trackOf[i]!, 3, 'patch_change', [c, c == 9 ? 0 : programs[i] ?? 0]));
  }
  for (final i in lanes) {
    final lane = p.lanes[i];
    final c = ch[i]!;
    for (final n in lane.notes) {
      final tick = n.step * 4;
      final pitch = drumNote[lane.part] ?? n.midi;
      evs.add((
        tick ~/ 16,
        tick % 16,
        trackOf[i]!,
        5,
        'note',
        [c, pitch.clamp(0, 127), (n.vel * 127).floor().clamp(1, 127), n.len * 4],
      ));
    }
  }
  evs.sort((a, b) {
    for (final d in [a.$1 - b.$1, a.$2 - b.$2, a.$3 - b.$3, a.$4 - b.$4]) {
      if (d != 0) return d;
    }
    return 0;
  });
  final seq = <List<int>>[
    [MidiVocab.bos, ...List.filled(MidiVocab.maxTokenSeq - 1, MidiVocab.pad)],
  ];
  var lastBeat = 0;
  for (final (beat, tick, track, _, name, rest) in evs) {
    seq.add(MidiVocab.row(name, [beat - lastBeat, tick, track, ...rest]));
    lastBeat = beat;
  }
  return seq;
}

int _keyToSf(int root) {
  var sf = (root * 7) % 12;
  if (sf > 6) sf -= 12;
  return sf;
}

/// Notes from generated rows, with ticks counted from [startTick].
List<ModelNote> decodeNotes(List<List<int>> rows, {int startTick = 0}) {
  var beat = startTick ~/ 16;
  final out = <ModelNote>[];
  for (final r in rows) {
    final d = MidiVocab.decode(r);
    if (d == null) continue;
    beat += d.$2[0];
    if (d.$1 != 'note') continue;
    final p = d.$2;
    out.add(ModelNote(beat * 16 + p[1], p[3], p[4], p[5], p[6]));
  }
  return out;
}

/// Total ticks spanned by the encoded prompt (beat of its last event).
int promptEndBeat(List<List<int>> rows) {
  var beat = 0;
  for (final r in rows) {
    final d = MidiVocab.decode(r);
    if (d != null) beat += d.$2[0];
  }
  return beat;
}

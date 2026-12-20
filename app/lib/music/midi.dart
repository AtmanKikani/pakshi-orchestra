import 'dart:math';
import 'dart:typed_data';

import '../data/catalog.dart';
import '../data/instruments.dart';
import 'model.dart';

/// Standard MIDI files where every note carries its call's intonation as
/// pitch bend (range set to 24 semitones) and its loudness as expression (CC11).
const _ppq = 480;
const _bendRange = 24;

class _Ev {
  final int tick, order;
  final List<int> bytes;
  _Ev(this.tick, this.bytes, [this.order = 1]);
}

List<int> _vlq(int v) {
  final out = <int>[v & 0x7f];
  v >>= 7;
  while (v > 0) {
    out.insert(0, (v & 0x7f) | 0x80);
    v >>= 7;
  }
  return out;
}

List<int> _track(List<_Ev> evs) {
  evs.sort((a, b) => a.tick != b.tick ? a.tick - b.tick : a.order - b.order);
  final data = <int>[];
  var last = 0;
  for (final e in evs) {
    data
      ..addAll(_vlq(e.tick - last))
      ..addAll(e.bytes);
    last = e.tick;
  }
  data.addAll([0x00, 0xff, 0x2f, 0x00]);
  return [0x4d, 0x54, 0x72, 0x6b, ..._u32(data.length), ...data];
}

List<int> _u32(int v) => [(v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff];

List<int> _name(String s) {
  final b = s.codeUnits.map((c) => c > 127 ? 63 : c).toList();
  return [0xff, 0x03, ..._vlq(b.length), ...b];
}

/// Notes and bends for one note playing a call's intonation, starting at [tick].
void _gesture(
  List<_Ev> evs,
  int ch,
  int tick,
  int note,
  double offsetCents,
  CallUnit u,
  double ticksPerSec, {
  double scale = 1,
  int vel = 100,
}) {
  evs.add(_Ev(tick, [0x90 | ch, note.clamp(0, 127), vel.clamp(1, 127)], 2));
  int? lastBend, lastCc;
  final frames = u.cents.length;
  for (var i = 0; i < frames; i += 2) {
    final t = tick + (i * u.hop * scale * ticksPerSec).round();
    final bend = ((u.cents[i] + offsetCents) / (_bendRange * 100) * 8191).round().clamp(-8192, 8191) + 8192;
    final cc = (pow(u.amp[i].clamp(0.0, 1.0), 0.6) * 127).round();
    if (bend != lastBend) evs.add(_Ev(t, [0xe0 | ch, bend & 0x7f, bend >> 7], 1));
    if (cc != lastCc) evs.add(_Ev(t, [0xb0 | ch, 11, cc], 1));
    lastBend = bend;
    lastCc = cc;
  }
  final end = tick + (frames * u.hop * scale * ticksPerSec).round();
  evs.add(_Ev(end, [0x80 | ch, note.clamp(0, 127), 0], 0));
}

List<_Ev> _setup(int ch, int program, String name) => [
  _Ev(0, _name(name), 0),
  _Ev(0, [0xc0 | ch, program], 0),
  for (final (cc, v) in const [(101, 0), (100, 0), (6, _bendRange), (38, 0)]) _Ev(0, [0xb0 | ch, cc, v], 0),
];

Uint8List _file(List<List<int>> tracks) => Uint8List.fromList([
  0x4d,
  0x54,
  0x68,
  0x64,
  ..._u32(6),
  0,
  1,
  0,
  tracks.length,
  _ppq >> 8,
  _ppq & 0xff,
  ...tracks.expand((t) => t),
]);

List<int> _tempoTrack(int bpm) {
  final us = (60000000 / bpm).round();
  return _track([
    _Ev(0, [0xff, 0x51, 0x03, (us >> 16) & 0xff, (us >> 8) & 0xff, us & 0xff]),
  ]);
}

/// One call on its own: a single note at the call's pitch, bending like the bird.
Uint8List callToMidi(Species sp, CallUnit u, {int program = 40}) {
  const bpm = 120;
  final note = u.rootMidi.round();
  final evs = _setup(0, program, '${sp.common} XC${u.xc}');
  _gesture(evs, 0, 0, note, (u.rootMidi - note) * 100, u, _ppq * bpm / 60);
  return _file([_tempoTrack(bpm), _track(evs)]);
}

/// The whole piece: one track per bird. Lanes played by an instrument get its
/// General MIDI program; every note bends with its call (time-scaled to the
/// note, as the app plays it).
Uint8List projectToMidi(Project p, Catalog cat, InstrumentSet inst) {
  final ticksPerStep = _ppq ~/ 4;
  final ticksPerSec = _ppq * p.bpm / 60;
  final stepSec = 60 / p.bpm / 4;
  final tracks = [_tempoTrack(p.bpm)];
  var ch = 0;
  for (final lane in p.lanes) {
    final sp = cat.byCode[lane.speciesCode];
    if (sp == null || lane.muted) continue;
    final u = sp.units[lane.unit.clamp(0, sp.units.length - 1)];
    if (ch == 9) ch++; // channel 10 is drums in General MIDI
    final program = inst.byId[lane.sound]?.gmProgram ?? 79; // a bird on its own: ocarina-ish whistle
    final evs = _setup(ch, program, '${sp.common} (${lane.part.label}, ${soundLabel(lane.sound, inst)})');
    for (final n in lane.notes) {
      final note = (p.tuned && !lane.part.raw) ? n.midi : u.rootMidi.round();
      final gSec = u.cents.length * u.hop;
      final noteSec = n.len * stepSec;
      final scale = (lane.part.oneShot || gSec <= noteSec) ? 1.0 : max(0.25, noteSec / gSec);
      _gesture(evs, ch, n.step * ticksPerStep, note, 0, u, ticksPerSec, scale: scale, vel: (n.vel * 127).round());
    }
    tracks.add(_track(evs));
    ch = (ch + 1) % 16;
  }
  return _file(tracks);
}

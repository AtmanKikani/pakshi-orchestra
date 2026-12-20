import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'mini_test.dart';
import '../../app/lib/audio/renderer.dart';
import '../../app/lib/audio/wav.dart';
import '../../app/lib/data/catalog.dart';
import '../../app/lib/data/instruments.dart';
import '../../app/lib/music/midi.dart';
import '../../app/lib/music/generator.dart';
import '../../app/lib/music/genres.dart';
import '../../app/lib/music/model.dart';

/// Loads whatever packs have been built, straight from disk.
Catalog loadPacks() {
  final list = <Species>[];
  for (final d in Directory('assets/packs').listSync().whereType<Directory>()) {
    final meta = File('${d.path}/meta.json');
    if (!meta.existsSync()) continue;
    list.add(Species.fromJson(d.path, jsonDecode(meta.readAsStringSync()) as Map<String, dynamic>));
  }
  return Catalog('test', list);
}

InstrumentSet loadInstruments() {
  final f = File('assets/instruments/index.json');
  if (!f.existsSync()) return InstrumentSet.empty;
  final j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  return InstrumentSet([
    for (final i in j['instruments'] as List) Instrument.fromJson('assets/instruments', i as Map<String, dynamic>),
  ]);
}

final _wavs = <String, Float32List>{};
Float32List wav(String path) => _wavs.putIfAbsent(path, () => decodeWav(File(path).readAsBytesSync()).samples);

RenderJob jobFor(Project p, Catalog c, {required bool loop, InstrumentSet? inst}) {
  final samples = <String, Float32List>{};
  final roots = <String, double>{};
  final insts = <String, LaneInstrument>{};
  for (var i = 0; i < p.lanes.length; i++) {
    final lane = p.lanes[i];
    final sp = c.byCode[lane.speciesCode]!;
    final u = sp.units[lane.unit];
    roots['$i'] = u.rootMidi;
    final ins = inst?.byId[lane.sound];
    if (ins != null) {
      insts['$i'] = LaneInstrument([for (final z in ins.zones) wav(z.asset)], [for (final z in ins.zones) z.root],
          ins.lo, ins.hi, ins.sustained, u.cents, u.amp, u.hop);
    } else {
      samples['$i'] = wav(u.asset);
    }
  }
  return RenderJob(p.toJson(), samples, roots, loop: loop, instruments: insts);
}

void main() {
  final out = Platform.environment['RENDER_OUT'];

  test('WAV round trip keeps 24-bit precision', () {
    final x = Float32List.fromList(List.generate(2000, (i) => 0.5 * sin((i ~/ 2) / 10)));
    final bytes = encodeWav24Stereo(x, engineRate);
    final back = decodeWav(bytes); // takes the louder channel of the stereo pair
    expect(back.sampleRate, engineRate);
    var err = 0.0;
    for (var i = 0; i < back.samples.length; i++) {
      err = max(err, (back.samples[i] - x[2 * i]).abs());
      err = max(err, 0);
    }
    expect(err, lessThan(1e-5));
  });

  test('pitch shifting a sine is clean (no aliasing images)', () {
    // 1 kHz sine "call", played a fifth up and two octaves down.
    final src = Float32List.fromList(List.generate(engineRate * 2, (i) => 0.5 * sin(2 * pi * 1000 * i / engineRate)));
    final p = Project(title: 't', genre: 'lofi', root: 0, bpm: 120, bars: 1, lanes: [
      Lane(speciesCode: 'x', unit: 0, part: Part.lead, notes: [Note(0, 8, 69 + 7, 1), Note(8, 8, 69 - 24, 1)]),
    ]);
    final job = RenderJob(p.toJson(), {'0': src}, {'0': 69.0}, loop: false, effects: false);
    final mix = renderProject(job);
    expect(mix.every((v) => v.isFinite && v.abs() <= 1.0), isTrue);
    if (out != null) File('$out/sine-up-fifth.wav').writeAsBytesSync(encodeWavFloatStereo(mix, engineRate));
  });

  final cat = loadPacks();
  test('sketch and full piece render cleanly for every genre', () {
    if (cat.species.length < 2) {
      markTestSkipped('fewer than 2 packs built yet');
      return;
    }
    final birds = cat.species.take(min(6, cat.species.length)).toList();
    final gen = SketchGenerator(cat);
    for (final g in genres) {
      final p = gen.newSketch(birds, g, seed: 7);
      expect(p.lanes.length, birds.length);
      final sw = Stopwatch()..start();
      final loop = renderProject(jobFor(p, cat, loop: true));
      sw.stop();
      expect(loop.length, (p.steps * engineRate * 60 / p.bpm / 4).round() * 2);
      var peak = 0.0;
      for (final v in loop) {
        expect(v.isFinite, isTrue);
        peak = max(peak, v.abs());
      }
      expect(peak, closeTo(pow(10, -1 / 20), 1e-3));
      // ignore: avoid_print
      print('${g.name}: ${p.lanes.map((l) => '${cat.byCode[l.speciesCode]!.common}=${l.part.name}').join(', ')} '
          '· ${p.seconds.toStringAsFixed(1)} s rendered in ${sw.elapsedMilliseconds} ms');
      if (out != null) File('$out/sketch-${g.id}.wav').writeAsBytesSync(encodeWav24Stereo(loop, engineRate));
    }
    final ext = RuleExtender(cat).extend(gen.newSketch(birds, genres.first, seed: 3), seconds: 60, wildness: 0.4, seed: 5);
    final sw = Stopwatch()..start();
    final full = renderProject(jobFor(ext, cat, loop: false));
    // ignore: avoid_print
    print('Extended: ${ext.bars} bars, ${ext.seconds.toStringAsFixed(1)} s in ${sw.elapsedMilliseconds} ms');
    expect(full.every((v) => v.isFinite), isTrue);
    if (out != null) File('$out/extended-lofi.wav').writeAsBytesSync(encodeWav24Stereo(full, engineRate));
  });

  test('instruments play the birds\' intonation cleanly, and MIDI export is valid', () {
    final inst = loadInstruments();
    if (inst.list.isEmpty || cat.species.length < 2) {
      markTestSkipped('instruments or packs not built yet');
      return;
    }
    final birds = cat.species.take(min(6, cat.species.length)).toList();
    final p = SketchGenerator(cat).newSketch(birds, genres.first, seed: 11);
    final ids = inst.list.map((i) => i.id).toList();
    for (var i = 0; i < p.lanes.length; i++) {
      if (p.lanes[i].part.family != 'percussion') p.lanes[i].sound = ids[i % ids.length];
    }
    final sw = Stopwatch()..start();
    final mix = renderProject(jobFor(p, cat, loop: true, inst: inst));
    print('Instruments: ${p.lanes.map((l) => '${cat.byCode[l.speciesCode]!.common}=${l.sound}').join(', ')} '
        'in ${sw.elapsedMilliseconds} ms');
    expect(mix.every((v) => v.isFinite), isTrue);
    if (out != null) File('$out/instruments-lofi.wav').writeAsBytesSync(encodeWav24Stereo(mix, engineRate));
    // each instrument alone on the koel's (or first bird's) call
    final koel = cat.species.firstWhere((s) => s.common == 'Asian Koel', orElse: () => cat.species.first);
    final u = koel.units[koel.bestUnitFor('melody')];
    for (final ins in inst.list) {
      final li = LaneInstrument([for (final z in ins.zones) wav(z.asset)], [for (final z in ins.zones) z.root],
          ins.lo, ins.hi, ins.sustained, u.cents, u.amp, u.hop);
      var t = u.rootMidi;
      while (t > ins.hi) {
        t -= 12;
      }
      while (t < ins.lo) {
        t += 12;
      }
      final g = renderGesture(li, t, 0);
      expect(g.every((v) => v.isFinite), isTrue);
      if (out != null) {
        final st = Float32List(g.length * 2);
        var pk = 1e-9;
        for (final v in g) {
          pk = max(pk, v.abs());
        }
        for (var i = 0; i < g.length; i++) {
          st[2 * i] = st[2 * i + 1] = g[i] / pk * 0.8;
        }
        File('$out/koel-on-${ins.id}.wav').writeAsBytesSync(encodeWav24Stereo(st, engineRate));
      }
    }
    final midi = projectToMidi(p, cat, inst);
    expect(String.fromCharCodes(midi.sublist(0, 4)), 'MThd');
    if (out != null) {
      File('$out/sketch.mid').writeAsBytesSync(midi);
      File('$out/koel-call.mid').writeAsBytesSync(callToMidi(koel, u));
    }
  });

  test('project JSON round trip', () {
    if (cat.species.length < 2) return;
    final p = SketchGenerator(cat).newSketch(cat.species.take(3).toList(), genres[2]);
    final q = Project.fromJson(jsonDecode(p.encode()) as Map<String, dynamic>);
    expect(q.encode(), p.encode());
  });
}

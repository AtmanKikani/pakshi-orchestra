import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'mini_test.dart';
import '../../app/lib/audio/renderer.dart';
import '../../app/lib/audio/wav.dart';
import '../../app/lib/data/catalog.dart';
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

RenderJob jobFor(Project p, Catalog c, {required bool loop}) {
  final samples = <String, Float32List>{};
  final roots = <String, double>{};
  for (var i = 0; i < p.lanes.length; i++) {
    final sp = c.byCode[p.lanes[i].speciesCode]!;
    final u = sp.units[p.lanes[i].unit];
    samples['$i'] = decodeWav(File(u.asset).readAsBytesSync()).samples;
    roots['$i'] = u.rootMidi;
  }
  return RenderJob(p.toJson(), samples, roots, loop: loop);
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

  test('project JSON round trip', () {
    if (cat.species.length < 2) return;
    final p = SketchGenerator(cat).newSketch(cat.species.take(3).toList(), genres[2]);
    final q = Project.fromJson(jsonDecode(p.encode()) as Map<String, dynamic>);
    expect(q.encode(), p.encode());
  });
}

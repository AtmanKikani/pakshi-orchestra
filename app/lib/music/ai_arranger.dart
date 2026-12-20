import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../data/catalog.dart';
import '../data/instruments.dart';
import 'ai_model.dart';
import 'arranger.dart';
import 'generator.dart';
import 'midi_tokens.dart';
import 'model.dart';

/// Where the model lives on the phone (app-private external storage, so it
/// can also be copied in over USB while testing).
Future<Directory> modelDir() async {
  final base =
      (Platform.isAndroid ? await getExternalStorageDirectory() : null) ?? await getApplicationSupportDirectory();
  final d = Directory('${base.path}/models');
  await d.create(recursive: true);
  return d;
}

/// The model ships inside the APK (assets/model). ONNX Runtime needs real
/// files, so the first use copies them out once.
Future<bool> modelBundled() async {
  try {
    await rootBundle.load('assets/model/${AiModel.tokenFile}');
    return true;
  } catch (e) {
    debugPrint('model not bundled: $e');
    return false;
  }
}

Future<Directory> ensureModel() async {
  final dir = await modelDir();
  if (AiModel.isPresent(dir)) return dir;
  for (final name in [AiModel.tokenFile, AiModel.baseFile]) {
    final data = await rootBundle.load('assets/model/$name');
    final part = File('${dir.path}/$name.part');
    await part.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
    await part.rename('${dir.path}/$name');
  }
  return dir;
}

/// Where the app fetches the model from (set at build time with --dart-define=MODEL_URL=...).
const modelUrl = String.fromEnvironment('MODEL_URL');

/// Downloads the two model files into [modelDir], resuming nothing but
/// writing to a temporary name first so a dropped connection never leaves a
/// half file that looks complete.
Future<void> downloadModel(void Function(double progress) onProgress) async {
  final dir = await modelDir();
  const files = [(AiModel.tokenFile, 29640678), (AiModel.baseFile, 207138439)];
  final total = files.fold(0, (s, f) => s + f.$2);
  var done = 0;
  final client = http.Client();
  try {
    for (final (name, size) in files) {
      final dest = File('${dir.path}/$name');
      if (dest.existsSync() && dest.lengthSync() == size) {
        done += size;
        continue;
      }
      final part = File('${dest.path}.part');
      final res = await client.send(http.Request('GET', Uri.parse('$modelUrl/$name')));
      if (res.statusCode != 200) throw HttpException('Model download failed: ${res.statusCode}');
      final sink = part.openWrite();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        done += chunk.length;
        onProgress(done / total);
      }
      await sink.close();
      await part.rename(dest.path);
    }
  } finally {
    client.close();
  }
}

/// Extends a sketch with the on-device MIDI model. The arranger still lays
/// out the song (intro, verses, choruses, outro, drums, textures); the model,
/// primed with the sketch, writes the melodic and bass material: its first
/// eight bars become the verses, the next eight the choruses. Any part the
/// model leaves silent in a section keeps the arranger's notes.
class AiExtender {
  final Catalog catalog;
  final InstrumentSet instruments;
  final AiModel model;
  AiExtender(this.catalog, this.instruments, this.model);

  Future<Project> extend(
    Project sketch, {
    required int seconds,
    required double wildness,
    required int seed,
    void Function(double)? onProgress,
  }) async {
    final piece = RuleExtender(catalog).extend(sketch, seconds: seconds, wildness: wildness, seed: seed);
    const tonal = {Part.lead, Part.arp, Part.pad, Part.bass};
    final melodic = {
      for (var i = 0; i < sketch.lanes.length; i++)
        if (tonal.contains(sketch.lanes[i].part)) i,
    };
    if (melodic.isEmpty) return piece;
    final drums = {
      for (var i = 0; i < sketch.lanes.length; i++)
        if (drumNote.containsKey(sketch.lanes[i].part)) i,
    };
    final programs = {for (final i in melodic) i: instruments.byId[sketch.lanes[i].sound]?.gmProgram ?? 79};
    final prompt = encodeProject(sketch, lanes: {...melodic, ...drums}, programs: programs);
    final ch = laneChannels(sketch);
    final sketchBeats = sketch.bars * 4;
    final rows = await model.generate(
      prompt,
      channels: {for (final i in melodic) ch[i]!},
      untilBeat: sketchBeats + 16 * 4,
      maxEvents: 600,
      temperature: 0.85 + 0.35 * wildness,
      seed: seed,
      onProgress: onProgress,
    );
    final notes = decodeNotes(rows, startTick: promptEndBeat(prompt) * 16);
    // material[lane][bar] = notes in that bar (bar 0 = first bar after the sketch)
    final material = <int, Map<int, List<Note>>>{};
    for (final n in notes) {
      final lane = melodic.firstWhere((i) => ch[i] == n.channel, orElse: () => -1);
      if (lane < 0) continue;
      final step = (n.tick / 4).round() - sketch.steps;
      if (step < 0) continue;
      final bar = step ~/ 16;
      if (bar >= 16) continue;
      material
          .putIfAbsent(lane, () => {})
          .putIfAbsent(bar, () => [])
          .add(Note(step % 16, (n.duration / 4).round().clamp(1, 16), n.pitch, (n.velocity / 127).clamp(0.2, 1.0)));
    }
    // lay the material over the verses (A) and choruses (B) of the arranged piece
    final form = pieceForm(piece.bars);
    var bar0 = 0;
    for (final s in form) {
      if (s.name == 'A' || s.name == 'B') {
        for (final i in melodic) {
          final m = material[i];
          if (m == null) continue;
          final from = s.name == 'A' ? 0 : 8;
          final got = [for (var b = 0; b < 8; b++) ...?m[from + b]];
          if (got.length < 2) continue; // the model left this part out here: keep the arranger's
          final lane = piece.lanes[i];
          lane.notes.removeWhere((n) => n.step >= bar0 * 16 && n.step < (bar0 + s.bars) * 16);
          for (var b = 0; b < s.bars; b++) {
            for (final n in m[from + b % 8] ?? const <Note>[]) {
              lane.notes.add(Note((bar0 + b) * 16 + n.step, n.len, n.midi, n.vel));
            }
          }
        }
      }
      bar0 += s.bars;
    }
    for (final l in piece.lanes) {
      l.notes.sort((a, b) => a.step - b.step);
    }
    piece.title = '${sketch.title} · AI';
    return piece;
  }
}

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'midi_tokens.dart';

/// SkyTNT midi-model (tv2o-medium, Apache 2.0), int8, run on the phone with
/// ONNX Runtime. A base transformer reads one event per step (with a KV cache)
/// and a small token model spells out that event's parameters.
class AiModel {
  final OrtSession base, token;
  final List<String> baseInputs, tokenInputs;
  AiModel._(this.base, this.token, this.baseInputs, this.tokenInputs);

  static const baseFile = 'model_base.int8.onnx';
  static const tokenFile = 'model_token.int8.onnx';
  static AiModel? _loaded;

  static bool isPresent(Directory dir) =>
      File('${dir.path}/$baseFile').existsSync() && File('${dir.path}/$tokenFile').existsSync();

  static Future<AiModel> load(Directory dir) async {
    if (_loaded != null) return _loaded!;
    final ort = OnnxRuntime();
    final opts = OrtSessionOptions(intraOpNumThreads: 4);
    final base = await ort.createSession('${dir.path}/$baseFile', options: opts);
    final token = await ort.createSession('${dir.path}/$tokenFile', options: opts);
    // input names are fixed by the export (querying them crashes the Android binding on dynamic shapes)
    final bi = [
      for (var l = 0; l < 12; l++)
        for (final kv in ['key', 'value']) 'past_key_values.$l.$kv',
    ];
    final ti = [
      for (var l = 0; l < 3; l++)
        for (final kv in ['key', 'value']) 'past_key_values.$l.$kv',
    ];
    return _loaded = AiModel._(base, token, bi, ti);
  }

  /// Continues [prompt] with note events on [channels] only, until the music
  /// reaches [untilBeat] or [maxEvents] events. Returns the new event rows.
  Future<List<List<int>>> generate(
    List<List<int>> prompt, {
    required Set<int> channels,
    required int untilBeat,
    int maxEvents = 500,
    double temperature = 1.0,
    double topP = 0.95,
    int topK = 20,
    int seed = 1,
    void Function(double progress)? onProgress,
  }) async {
    final rng = Random(seed);
    final allowedChannel = {for (final c in channels) MidiVocab.paramBase['channel']! + c};
    final out = <List<int>>[];
    var beat = promptEndBeat(prompt);
    final startBeat = beat;
    final past = <String, OrtValue>{};
    final emptyHidden = await OrtValue.fromList(Float32List(0), [1, 0, 1024]);
    final disposable = <OrtValue>[];
    Future<OrtValue> zeros(List<int> shape) async {
      final v = await OrtValue.fromList(Float32List(0), shape);
      disposable.add(v);
      return v;
    }

    var x = prompt;
    try {
      for (var e = 0; e < maxEvents && beat < untilBeat; e++) {
        final feeds = <String, OrtValue>{
          'x': await OrtValue.fromList(Int64List.fromList(x.expand((r) => r).toList()), [1, x.length, 8]),
        };
        for (final name in baseInputs) {
          if (!name.startsWith('past_key_values')) continue;
          feeds[name] = past[name] ?? await zeros([1, 16, 0, 64]);
        }
        final res = await base.run(feeds);
        await feeds['x']!.dispose();
        for (final k in past.keys.toList()) {
          await past[k]!.dispose();
        }
        past.clear();
        for (final entry in res.entries) {
          if (entry.key.startsWith('present')) past[entry.key.replaceFirst('present', 'past_key_values')] = entry.value;
        }
        var hidden = res['hidden']!;
        if (x.length > 1) {
          // keep only the last position's state
          final all = await hidden.asFlattenedList();
          final last = Float32List.fromList(all.sublist(all.length - 1024).cast<double>());
          await hidden.dispose();
          hidden = await OrtValue.fromList(last, [1, 1, 1024]);
        }
        final row = await _event(hidden, emptyHidden, allowedChannel, temperature, topP, topK, rng);
        await hidden.dispose();
        out.add(row);
        final d = MidiVocab.decode(row);
        if (d != null) beat += d.$2[0];
        x = [row];
        onProgress?.call(((beat - startBeat) / max(1, untilBeat - startBeat)).clamp(0.0, 1.0));
      }
    } finally {
      for (final v in [...past.values, ...disposable, emptyHidden]) {
        await v.dispose();
      }
    }
    return out;
  }

  Future<List<int>> _event(
    OrtValue hidden,
    OrtValue emptyHidden,
    Set<int> allowedChannel,
    double temp,
    double topP,
    int topK,
    Random rng,
  ) async {
    final toks = <int>[];
    final tpast = <String, OrtValue>{};
    String? event;
    try {
      for (var i = 0; i < MidiVocab.maxTokenSeq; i++) {
        List<int> allowed;
        if (i == 0) {
          allowed = [MidiVocab.eventId['note']!];
        } else {
          final params = MidiVocab.events[event]!;
          if (i > params.length) break;
          final name = params[i - 1];
          final base = MidiVocab.paramBase[name]!;
          allowed = [for (var k = 0; k < MidiVocab.sizes[name]!; k++) base + k];
          if (name == 'channel') allowed = allowed.where(allowedChannel.contains).toList();
          if (name == 'time1') allowed = allowed.take(8).toList(); // at most a couple of bars of silence
        }
        final feeds = <String, OrtValue>{
          'hidden': i == 0 ? hidden : emptyHidden,
          'x': await OrtValue.fromList(Int64List.fromList(i == 0 ? const [] : [toks.last]), [1, i == 0 ? 0 : 1]),
        };
        for (final name in tokenInputs) {
          if (!name.startsWith('past_key_values')) continue;
          feeds[name] = tpast[name] ?? await OrtValue.fromList(Float32List(0), [1, 4, 0, 256]);
        }
        final res = await token.run(feeds);
        for (final entry in feeds.entries) {
          if (entry.key == 'hidden') continue;
          await entry.value.dispose(); // x and the previous caches
        }
        tpast.clear();
        for (final entry in res.entries) {
          if (entry.key.startsWith('present')) {
            tpast[entry.key.replaceFirst('present', 'past_key_values')] = entry.value;
          }
        }
        final logits = (await res['y']!.asFlattenedList()).cast<double>();
        await res['y']!.dispose();
        final t = _sample(logits, allowed, temp, topP, topK, rng);
        toks.add(t);
        if (i == 0) event = MidiVocab.idEvent[t];
      }
    } finally {
      for (final v in tpast.values) {
        await v.dispose();
      }
    }
    while (toks.length < MidiVocab.maxTokenSeq) {
      toks.add(MidiVocab.pad);
    }
    return toks;
  }

  static int _sample(List<double> logits, List<int> allowed, double temp, double topP, int topK, Random rng) {
    final n = logits.length;
    final base = n - MidiVocab.vocabSize; // logits of the last position
    var mx = -double.infinity;
    for (final a in allowed) {
      mx = max(mx, logits[base + a]);
    }
    final probs = [for (final a in allowed) (a, exp((logits[base + a] - mx) / temp))]
      ..sort((p, q) => q.$2.compareTo(p.$2));
    final top = probs.take(topK).toList();
    final sum = top.fold(0.0, (s, p) => s + p.$2);
    final kept = <(int, double)>[];
    var cum = 0.0;
    for (final p in top) {
      if (cum >= topP) break;
      kept.add(p);
      cum += p.$2 / sum;
    }
    final total = kept.fold(0.0, (s, p) => s + p.$2);
    var r = rng.nextDouble() * total;
    for (final p in kept) {
      r -= p.$2;
      if (r <= 0) return p.$1;
    }
    return kept.last.$1;
  }
}

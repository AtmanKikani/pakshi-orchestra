import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../data/catalog.dart';
import '../music/model.dart';
import 'renderer.dart';
import 'wav.dart';

/// Owns the SoLoud engine. Songs are rendered offline (see renderer.dart)
/// and handed to SoLoud as float WAV, so playback adds no resampling at 48 kHz.
class AudioEngine {
  AudioEngine._();
  static final instance = AudioEngine._();

  final _bank = <String, Float32List>{};
  AudioSource? _song;
  SoundHandle? _songHandle;
  AudioSource? _preview;
  SoundHandle? _previewHandle;
  Float32List? lastMix;
  double lastSeconds = 0;
  final playing = ValueNotifier<bool>(false);

  Future<void> init() async {
    if (SoLoud.instance.isInitialized) return;
    await SoLoud.instance.init(sampleRate: engineRate, bufferSize: 1024, channels: Channels.stereo);
  }

  Future<Float32List> sample(String asset) async {
    final cached = _bank[asset];
    if (cached != null) return cached;
    final data = await rootBundle.load(asset);
    final pcm = decodeWav(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    if (pcm.sampleRate != engineRate) {
      throw StateError('$asset is ${pcm.sampleRate} Hz; packs are built at $engineRate Hz');
    }
    return _bank[asset] = pcm.samples;
  }

  /// Plays one call unit as recorded (Library, Bird detail, part previews).
  Future<void> previewUnit(CallUnit u) async {
    await init();
    await stopPreview();
    final data = await rootBundle.load(u.asset);
    _preview = await SoLoud.instance.loadMem(u.asset, data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    _previewHandle = await SoLoud.instance.play(_preview!);
  }

  /// Plays a Xeno-canto file straight from the web (live search preview).
  Future<void> previewUrl(String url) async {
    await init();
    await stopPreview();
    _preview = await SoLoud.instance.loadUrl(url);
    _previewHandle = await SoLoud.instance.play(_preview!);
  }

  Future<void> stopPreview() async {
    if (_previewHandle != null) await SoLoud.instance.stop(_previewHandle!);
    if (_preview != null) await SoLoud.instance.disposeSource(_preview!);
    _preview = null;
    _previewHandle = null;
  }

  Future<Float32List> render(Project p, Catalog catalog, {required bool loop}) async {
    final samples = <String, Float32List>{};
    final roots = <String, double>{};
    for (var i = 0; i < p.lanes.length; i++) {
      final sp = catalog.byCode[p.lanes[i].speciesCode];
      if (sp == null || sp.units.isEmpty) continue;
      final u = sp.units[p.lanes[i].unit.clamp(0, sp.units.length - 1)];
      samples['$i'] = await sample(u.asset);
      roots['$i'] = u.rootMidi;
    }
    final job = RenderJob(p.toJson(), samples, roots, loop: loop);
    final mix = await Isolate.run(() => renderProject(job));
    lastMix = mix;
    lastSeconds = mix.length / 2 / engineRate;
    return mix;
  }

  Future<void> playMix(Float32List mix, {required bool loop}) async {
    await init();
    await stop();
    final wav = encodeWavFloatStereo(mix, engineRate);
    _song = await SoLoud.instance.loadMem('mix-${DateTime.now().microsecondsSinceEpoch}.wav', wav);
    _songHandle = await SoLoud.instance.play(_song!, looping: loop);
    playing.value = true;
    if (!loop) {
      _song!.allInstancesFinished.first.then((_) => playing.value = false);
    }
  }

  Duration position() {
    final h = _songHandle;
    if (h == null || !SoLoud.instance.getIsValidVoiceHandle(h)) return Duration.zero;
    return SoLoud.instance.getPosition(h);
  }

  Future<void> stop() async {
    playing.value = false;
    if (_songHandle != null && SoLoud.instance.getIsValidVoiceHandle(_songHandle!)) {
      await SoLoud.instance.stop(_songHandle!);
    }
    if (_song != null) await SoLoud.instance.disposeSource(_song!);
    _song = null;
    _songHandle = null;
  }
}

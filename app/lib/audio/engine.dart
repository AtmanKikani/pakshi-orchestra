import 'dart:async';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../data/catalog.dart';
import '../data/instruments.dart';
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
    _previewHandle = SoLoud.instance.play(_preview!);
  }

  /// Plays one call performed by an instrument, at the call's own pitch.
  Future<void> previewGesture(CallUnit u, Instrument ins) async {
    await init();
    await stopPreview();
    final li = await laneInstrument(ins, u);
    final voice = await Isolate.run(() {
      var t = u.rootMidi;
      while (t < li.lo) {
        t += 12;
      }
      while (t > li.hi) {
        t -= 12;
      }
      return renderGesture(li, t, 0);
    });
    var peak = 1e-9;
    for (final v in voice) {
      peak = max(peak, v.abs());
    }
    final k = 0.8 / peak;
    final st = Float32List(voice.length * 2);
    for (var i = 0; i < voice.length; i++) {
      st[2 * i] = voice[i] * k;
      st[2 * i + 1] = voice[i] * k;
    }
    _preview = await SoLoud.instance.loadMem(
      'g-${DateTime.now().microsecondsSinceEpoch}.wav',
      encodeWavFloatStereo(st, engineRate),
    );
    _previewHandle = SoLoud.instance.play(_preview!);
  }

  /// Plays the call as recorded, or performed by [ins] when given.
  Future<void> previewCall(CallUnit u, Instrument? ins) => ins == null ? previewUnit(u) : previewGesture(u, ins);

  /// Plays a Xeno-canto file straight from the web (live search preview).
  Future<void> previewUrl(String url) async {
    await init();
    await stopPreview();
    _preview = await SoLoud.instance.loadUrl(url);
    _previewHandle = SoLoud.instance.play(_preview!);
  }

  Future<void> stopPreview() async {
    if (_previewHandle != null) await SoLoud.instance.stop(_previewHandle!);
    if (_preview != null) await SoLoud.instance.disposeSource(_preview!);
    _preview = null;
    _previewHandle = null;
  }

  Future<LaneInstrument> laneInstrument(Instrument ins, CallUnit u) async => LaneInstrument(
    [for (final z in ins.zones) await sample(z.asset)],
    [for (final z in ins.zones) z.root],
    ins.lo,
    ins.hi,
    ins.sustained,
    u.cents,
    u.amp,
    u.hop,
    unpitched: ins.unpitched,
  );

  Future<Float32List> render(Project p, Catalog catalog, InstrumentSet instruments, {required bool loop}) async {
    final samples = <String, Float32List>{};
    final roots = <String, double>{};
    final insts = <String, LaneInstrument>{};
    for (var i = 0; i < p.lanes.length; i++) {
      final lane = p.lanes[i];
      final sp = catalog.byCode[lane.speciesCode];
      if (sp == null || sp.units.isEmpty) continue;
      final u = sp.units[lane.unit.clamp(0, sp.units.length - 1)];
      roots['$i'] = u.rootMidi;
      final ins = instruments.byId[lane.sound];
      if (ins != null) {
        insts['$i'] = await laneInstrument(ins, u);
      } else {
        samples['$i'] = await sample(u.asset);
      }
    }
    final job = RenderJob(p.toJson(), samples, roots, loop: loop, instruments: insts);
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
    _songHandle = SoLoud.instance.play(_song!, looping: loop);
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

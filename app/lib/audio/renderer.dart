import 'dart:math';
import 'dart:typed_data';

import '../music/genres.dart';
import '../music/model.dart';

const engineRate = 48000;

/// Everything the renderer needs, plain data so it can cross to an isolate.
class RenderJob {
  final Map<String, dynamic> project;
  final Map<String, Float32List> samples; // per lane index as string
  final Map<String, double> roots; // per lane index: the call's own pitch (MIDI)
  final bool loop;
  final bool effects;
  RenderJob(this.project, this.samples, this.roots, {required this.loop, this.effects = true});
}

/// Offline mixer. Every note is rendered with band-limited windowed-sinc
/// resampling, so pitch-shifted calls stay clean, and the result is 32-bit
/// float. Rendering ahead also gives exact timing and a ready-made export.
Float32List renderProject(RenderJob job) {
  final p = Project.fromJson(job.project);
  final g = genreById(p.genre);
  final stepLen = engineRate * 60 / p.bpm / 4;
  final total = (p.steps * stepLen).round();
  final tail = engineRate * 3;
  final l = Float32List(total + tail);
  final r = Float32List(total + tail);

  final cache = <String, Float32List>{};
  for (var li = 0; li < p.lanes.length; li++) {
    final lane = p.lanes[li];
    final src = job.samples['$li'];
    if (lane.muted || src == null || src.isEmpty) continue;
    final root = job.roots['$li'] ?? 60;
    final angle = (lane.pan.clamp(-1.0, 1.0) + 1) * pi / 4;
    final panL = cos(angle), panR = sin(angle);
    final partGain = switch (lane.part) {
      Part.kick => 1.0,
      Part.snare => 0.8,
      Part.hat => 0.45,
      Part.bass => 0.9,
      Part.lead => 0.8,
      Part.arp => 0.55,
      Part.pad => 0.5,
      Part.texture => 0.5,
    };
    for (final n in lane.notes) {
      if (n.step >= p.steps) continue;
      var start = n.step * stepLen;
      if (n.step.isOdd) start += g.swing * stepLen;
      final rate = (p.tuned && !lane.part.raw) ? pow(2, (n.midi - root) / 12).toDouble() : 1.0;
      final natural = src.length / rate;
      double len;
      if (lane.part.oneShot) {
        len = natural;
      } else {
        len = min(natural, n.len * stepLen + 0.04 * engineRate);
      }
      final gate = lane.part.oneShot ? natural : n.len * stepLen;
      final gain = pow(n.vel, 1.5) * lane.volume * partGain;
      final voice = cache.putIfAbsent('$li:$rate', () => _pitched(src, rate));
      _addVoice(voice, start.round(), len.round(), gate.round(), gain.toDouble(), panL, panR, l, r);
    }
  }

  if (job.loop) {
    // Fold the dry tail back to the top so the loop joins without a click.
    for (var i = 0; i < tail; i++) {
      l[i % total] += l[total + i];
      r[i % total] += r[total + i];
    }
  }

  // Effects: optional warmth low-pass, then reverb.
  final n = job.loop ? total : total + tail;
  var ll = Float32List.sublistView(l, 0, n);
  var rr = Float32List.sublistView(r, 0, n);
  if (job.effects && g.lowpassHz > 0) {
    _biquadLowpass(ll, g.lowpassHz);
    _biquadLowpass(rr, g.lowpassHz);
  }
  if (job.effects && g.reverb > 0) {
    if (job.loop) {
      // Run the reverb over two passes and keep the second, so its tail wraps.
      final l2 = Float32List(n * 2)
        ..setAll(0, ll)
        ..setAll(n, ll);
      final r2 = Float32List(n * 2)
        ..setAll(0, rr)
        ..setAll(n, rr);
      Freeverb(g.room, g.reverb).process(l2, r2);
      ll = Float32List.sublistView(l2, n);
      rr = Float32List.sublistView(r2, n);
    } else {
      Freeverb(g.room, g.reverb).process(ll, rr);
    }
  }

  // Clean gain: scale the peak to -1 dBFS. No limiter, no clipping.
  var peak = 1e-9;
  for (var i = 0; i < n; i++) {
    peak = max(peak, max(ll[i].abs(), rr[i].abs()));
  }
  final k = pow(10, -1 / 20) / peak;
  final out = Float32List(n * 2);
  for (var i = 0; i < n; i++) {
    out[2 * i] = ll[i] * k;
    out[2 * i + 1] = rr[i] * k;
  }
  return out;
}

// ---------------------------------------------------------------- resampler

const _zeros = 12; // sinc zero crossings each side
const _res = 512; // table points per zero crossing
final Float64List _kernel = () {
  final t = Float64List(_zeros * _res + 2);
  for (var i = 0; i < t.length; i++) {
    final x = i / _res;
    final sinc = x == 0 ? 1.0 : sin(pi * x) / (pi * x);
    // Kaiser window, beta 9: about 90 dB stopband.
    final w = x >= _zeros ? 0.0 : _i0(9 * sqrt(1 - pow(x / _zeros, 2))) / _i0(9);
    t[i] = sinc * w;
  }
  return t;
}();

double _i0(double x) {
  var s = 1.0, term = 1.0;
  for (var k = 1; k < 40; k++) {
    term *= (x / (2 * k)) * (x / (2 * k));
    s += term;
    if (term < 1e-12) break;
  }
  return s;
}

double _k(double x) {
  x = x.abs();
  if (x >= _zeros) return 0;
  final f = x * _res;
  final i = f.floor();
  final fr = f - i;
  return _kernel[i] + (_kernel[i + 1] - _kernel[i]) * fr;
}

/// The call resampled to [rate], whole. Cached per lane and pitch: a piece
/// repeats the same few notes many times, so each is resampled only once.
Float32List _pitched(Float32List src, double rate) {
  if (rate == 1.0) return src;
  final cutoff = rate > 1 ? 1 / rate : 1.0; // lower the cutoff when shifting up, to stop aliasing
  final reach = (_zeros / cutoff).ceil();
  final n = (src.length / rate).floor();
  final out = Float32List(n);
  for (var j = 0; j < n; j++) {
    final pos = j * rate;
    final c = pos.floor();
    var acc = 0.0;
    final lo = max(0, c - reach + 1), hi = min(src.length - 1, c + reach);
    for (var t = lo; t <= hi; t++) {
      acc += src[t] * _k((pos - t) * cutoff);
    }
    out[j] = acc * cutoff;
  }
  return out;
}

void _addVoice(
  Float32List v,
  int start,
  int len,
  int gate,
  double gain,
  double panL,
  double panR,
  Float32List l,
  Float32List r,
) {
  final fadeIn = (0.002 * engineRate).round();
  final release = (0.04 * engineRate).round();
  len = min(len, v.length);
  for (var j = 0; j < len; j++) {
    final o = start + j;
    if (o >= l.length) break;
    var env = 1.0;
    if (j < fadeIn) env = j / fadeIn;
    final left = len - j; // never let a voice stop dead, even if the call is cut short
    if (left < fadeIn * 3) env *= left / (fadeIn * 3);
    if (j > gate) {
      final k = (j - gate) / release;
      if (k >= 1) break;
      env *= 0.5 * (1 + cos(pi * k));
    }
    final s = v[j] * env * gain;
    l[o] += s * panL;
    r[o] += s * panR;
  }
}

// ---------------------------------------------------------------- effects

void _biquadLowpass(Float32List x, double fc) {
  final w = 2 * pi * fc / engineRate;
  final q = 0.707;
  final alpha = sin(w) / (2 * q);
  final cw = cos(w);
  final a0 = 1 + alpha;
  final b0 = (1 - cw) / 2 / a0, b1 = (1 - cw) / a0, b2 = (1 - cw) / 2 / a0;
  final a1 = -2 * cw / a0, a2 = (1 - alpha) / a0;
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
  for (var i = 0; i < x.length; i++) {
    final x0 = x[i].toDouble();
    final y0 = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
    x2 = x1;
    x1 = x0;
    y2 = y1;
    y1 = y0;
    x[i] = y0;
  }
}

/// Freeverb (Jezar's public-domain design), scaled from 44.1 to 48 kHz.
class Freeverb {
  static const _combs = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617];
  static const _alls = [556, 441, 341, 225];
  static const _spread = 23;
  final double room, wet;
  Freeverb(this.room, this.wet);

  void process(Float32List l, Float32List r) {
    final scale = engineRate / 44100;
    final fb = 0.7 + 0.28 * room;
    const damp = 0.3;
    final cl = _combs.map((d) => _Comb((d * scale).round(), fb, damp)).toList();
    final cr = _combs.map((d) => _Comb(((d + _spread) * scale).round(), fb, damp)).toList();
    final al = _alls.map((d) => _Allpass((d * scale).round())).toList();
    final ar = _alls.map((d) => _Allpass(((d + _spread) * scale).round())).toList();
    final dry = 1 - wet * 0.5;
    const gainIn = 0.015;
    for (var i = 0; i < l.length; i++) {
      final input = (l[i] + r[i]) * gainIn;
      var ol = 0.0, or = 0.0;
      for (var k = 0; k < 8; k++) {
        ol += cl[k].tick(input);
        or += cr[k].tick(input);
      }
      for (var k = 0; k < 4; k++) {
        ol = al[k].tick(ol);
        or = ar[k].tick(or);
      }
      l[i] = l[i] * dry + ol * wet * 3;
      r[i] = r[i] * dry + or * wet * 3;
    }
  }
}

class _Comb {
  final Float64List buf;
  final double fb, damp;
  int i = 0;
  double store = 0;
  _Comb(int n, this.fb, this.damp) : buf = Float64List(n);
  double tick(double x) {
    final out = buf[i];
    store = out * (1 - damp) + store * damp;
    buf[i] = x + store * fb;
    if (++i >= buf.length) i = 0;
    return out;
  }
}

class _Allpass {
  final Float64List buf;
  int i = 0;
  _Allpass(int n) : buf = Float64List(n);
  double tick(double x) {
    final b = buf[i];
    buf[i] = x + b * 0.5;
    if (++i >= buf.length) i = 0;
    return b - x;
  }
}

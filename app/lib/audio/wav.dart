import 'dart:typed_data';

/// Mono float samples at a known rate.
class PcmBuffer {
  final Float32List samples;
  final int sampleRate;
  PcmBuffer(this.samples, this.sampleRate);
  double get seconds => samples.length / sampleRate;
}

/// Decodes PCM 16/24/32-bit integer or 32-bit float WAV into mono float.
/// Multi-channel files take the louder channel, matching the pack builder.
PcmBuffer decodeWav(Uint8List bytes) {
  final b = ByteData.sublistView(bytes);
  if (String.fromCharCodes(bytes.sublist(0, 4)) != 'RIFF' ||
      String.fromCharCodes(bytes.sublist(8, 12)) != 'WAVE') {
    throw const FormatException('Not a WAV file');
  }
  int pos = 12, fmt = 1, channels = 1, rate = 48000, bits = 16;
  int dataStart = -1, dataLen = 0;
  while (pos + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final len = b.getUint32(pos + 4, Endian.little);
    final body = pos + 8;
    if (id == 'fmt ') {
      fmt = b.getUint16(body, Endian.little);
      channels = b.getUint16(body + 2, Endian.little);
      rate = b.getUint32(body + 4, Endian.little);
      bits = b.getUint16(body + 14, Endian.little);
      if (fmt == 0xFFFE) fmt = b.getUint16(body + 24, Endian.little); // WAVE_FORMAT_EXTENSIBLE
    } else if (id == 'data') {
      dataStart = body;
      dataLen = len.clamp(0, bytes.length - body);
      break;
    }
    pos = body + len + (len & 1);
  }
  if (dataStart < 0) throw const FormatException('WAV has no data chunk');
  final bytesPer = bits ~/ 8;
  final frames = dataLen ~/ (bytesPer * channels);
  final chans = List.generate(channels, (_) => Float32List(frames));
  for (var i = 0; i < frames; i++) {
    for (var c = 0; c < channels; c++) {
      final o = dataStart + (i * channels + c) * bytesPer;
      double v;
      if (fmt == 3 && bits == 32) {
        v = b.getFloat32(o, Endian.little);
      } else if (bits == 16) {
        v = b.getInt16(o, Endian.little) / 32768.0;
      } else if (bits == 24) {
        var x = bytes[o] | (bytes[o + 1] << 8) | (bytes[o + 2] << 16);
        if (x & 0x800000 != 0) x -= 0x1000000;
        v = x / 8388608.0;
      } else if (bits == 32) {
        v = b.getInt32(o, Endian.little) / 2147483648.0;
      } else {
        throw FormatException('Unsupported WAV: $bits-bit');
      }
      chans[c][i] = v;
    }
  }
  if (channels == 1) return PcmBuffer(chans[0], rate);
  double energy(Float32List x) {
    var s = 0.0;
    for (final v in x) {
      s += v * v;
    }
    return s;
  }

  var best = chans[0];
  for (final c in chans.skip(1)) {
    if (energy(c) > energy(best)) best = c;
  }
  return PcmBuffer(best, rate);
}

/// 32-bit float stereo WAV, so the mix reaches the audio engine without
/// being quantised or re-encoded.
Uint8List encodeWavFloatStereo(Float32List interleaved, int sampleRate) {
  final dataLen = interleaved.length * 4;
  final out = ByteData(44 + dataLen);
  void str(int o, String s) {
    for (var i = 0; i < 4; i++) {
      out.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  out.setUint32(4, 36 + dataLen, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  out.setUint32(16, 16, Endian.little);
  out.setUint16(20, 3, Endian.little); // IEEE float
  out.setUint16(22, 2, Endian.little);
  out.setUint32(24, sampleRate, Endian.little);
  out.setUint32(28, sampleRate * 8, Endian.little);
  out.setUint16(32, 8, Endian.little);
  out.setUint16(34, 32, Endian.little);
  str(36, 'data');
  out.setUint32(40, dataLen, Endian.little);
  final bytes = out.buffer.asUint8List();
  bytes.setRange(44, 44 + dataLen, interleaved.buffer.asUint8List(interleaved.offsetInBytes, dataLen));
  return bytes;
}

/// 24-bit PCM stereo WAV for exports that other apps open.
Uint8List encodeWav24Stereo(Float32List interleaved, int sampleRate) {
  final n = interleaved.length;
  final dataLen = n * 3;
  final out = ByteData(44 + dataLen);
  void str(int o, String s) {
    for (var i = 0; i < 4; i++) {
      out.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  out.setUint32(4, 36 + dataLen, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  out.setUint32(16, 16, Endian.little);
  out.setUint16(20, 1, Endian.little);
  out.setUint16(22, 2, Endian.little);
  out.setUint32(24, sampleRate, Endian.little);
  out.setUint32(28, sampleRate * 6, Endian.little);
  out.setUint16(32, 6, Endian.little);
  out.setUint16(34, 24, Endian.little);
  str(36, 'data');
  out.setUint32(40, dataLen, Endian.little);
  // TPDF dither before truncating to 24 bits.
  var seed = 22222;
  double rnd() {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    return seed / 0x7fffffff;
  }

  var o = 44;
  for (var i = 0; i < n; i++) {
    final d = (rnd() - rnd());
    var x = (interleaved[i] * 8388607.0 + d).round();
    if (x > 8388607) x = 8388607;
    if (x < -8388608) x = -8388608;
    out.setUint8(o, x & 0xff);
    out.setUint8(o + 1, (x >> 8) & 0xff);
    out.setUint8(o + 2, (x >> 16) & 0xff);
    o += 3;
  }
  return out.buffer.asUint8List();
}

import 'dart:io';
import 'dart:typed_data';

/// Ghi waveform float32 [-1, 1] ra file WAV PCM 16-bit.
/// Khong phu thuoc package ngoai — tu viet header WAV 44 byte.
class WavWriter {
  /// Ghi [samples] (float32, [sampleRate] Hz, mono) ra [path].
  /// Tra ve File da ghi.
  static Future<File> writeFloat32(
    String path,
    Float32List samples, {
    int sampleRate = 24000,
  }) async {
    final pcm = Int16List(samples.length);
    for (var i = 0; i < samples.length; i++) {
      var v = samples[i];
      if (v > 1.0) v = 1.0;
      if (v < -1.0) v = -1.0;
      pcm[i] = (v * 32767).round();
    }
    return writePcm16(path, pcm, sampleRate: sampleRate);
  }

  /// Ghi PCM 16-bit mono ra [path].
  static Future<File> writePcm16(
    String path,
    Int16List pcm, {
    int sampleRate = 24000,
  }) async {
    final dataSize = pcm.length * 2;
    final out = BytesBuilder();
    // RIFF header
    out.add(_ascii('RIFF'));
    out.add(_u32(36 + dataSize));
    out.add(_ascii('WAVE'));
    out.add(_ascii('fmt '));
    out.add(_u32(16)); // fmt chunk size
    out.add(_u16(1)); // PCM
    out.add(_u16(1)); // mono
    out.add(_u32(sampleRate));
    out.add(_u32(sampleRate * 2)); // byte rate
    out.add(_u16(2)); // block align
    out.add(_u16(16)); // bits per sample
    out.add(_ascii('data'));
    out.add(_u32(dataSize));
    out.add(pcm.buffer.asUint8List());
    final f = File(path);
    await f.writeAsBytes(out.toBytes());
    return f;
  }

  static Uint8List _ascii(String s) =>
      Uint8List.fromList(s.codeUnits);

  static Uint8List _u16(int v) {
    final b = ByteData(2)..setUint16(0, v, Endian.little);
    return b.buffer.asUint8List();
  }

  static Uint8List _u32(int v) {
    final b = ByteData(4)..setUint32(0, v, Endian.little);
    return b.buffer.asUint8List();
  }
}

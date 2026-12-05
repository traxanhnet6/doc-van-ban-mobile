import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:doc_van_ban/services/vieneu_engine.dart';

/// Test bundle mobile (FP16/INT8) tai models/vieneu-nano-int8/:
/// load + tong hop cung cau/giong/seed nhu test FP32, so sanh chat luong.
/// Chay bang: flutter test test/vieneu_engine_int8_test.dart
void main() {
  const int8Dir = '/home/hatch/workspace/doc-van-ban-mobile/models/vieneu-nano-int8';
  const voicesJson =
      '/home/hatch/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json';

  test('synthesize bundle INT8/FP16, so voi FP32',
      timeout: const Timeout(Duration(minutes: 10)), () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final engine = VieNeuEngine();
    await engine.load(modelDir: int8Dir, threads: 4);
    expect(engine.isLoaded, isTrue);

    // Nap giong Minh Quan tu JSON.
    final raw = await File(voicesJson).readAsString();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final presets = data['presets'] as Map<String, dynamic>;
    final p = presets['Minh Quân'] as Map<String, dynamic>;
    final spk = Float32List(192);
    final spkRaw = p['speaker_emb'] as List;
    for (var i = 0; i < 192; i++) {
      spk[i] = (spkRaw[i] as num).toDouble();
    }
    final style = Float32List(50 * 256);
    var k = 0;
    for (final row in (p['style'] as List)) {
      for (final v in (row as List)) {
        style[k++] = (v as num).toDouble();
      }
    }

    const phonemes = 'sˈin tʃˈaː2w, t̪ˈoj lˌaː2 mˈiɲ kwˈən.';
    final t0 = DateTime.now();
    final wav = await engine.synthesizeChunk(
      phonemes,
      spk,
      style,
      steps: 16,
      cfg: 3.0,
      seed: 42, // cung seed voi test FP32 de so sanh sample-wise
    );
    final secs = DateTime.now().difference(t0).inMilliseconds / 1000.0;
    final peak = wav.map((e) => e.abs()).reduce((a, b) => a > b ? a : b);
    // ignore: avoid_print
    print('INT8/FP16: ${wav.length} samples '
        '(${(wav.length / 24000).toStringAsFixed(2)}s audio), '
        'peak=${peak.toStringAsFixed(3)}, '
        'thoi gian tong hop ${secs.toStringAsFixed(1)}s '
        '(RTF ${(secs / (wav.length / 24000)).toStringAsFixed(2)})');
    expect(wav.isNotEmpty, isTrue);
    expect(wav.length, greaterThan(24000));

    // Ghi file truoc de luon co mau nghe/phan tich du test pass hay fail.
    final out = File('/tmp/vieneu-engine-int8-test.wav');
    await _writeWav(out, wav);
    // ignore: avoid_print
    print('Wrote ${out.path}');

    // So sanh voi WAV FP32 da tong hop truoc (/tmp/vieneu-engine-test.wav).
    // KHONG so waveform sample-wise: sampler Euler hon loan, chi can lech
    // 1 frame o duration (do duration_predictor INT8 lech ~1%) la toan bo
    // quy dao doi pha -> tuong quan waveform ~0 du noi dung/giong giong nhau
    // (xem REPORT.md cua bundle). Kiem chung chat luong dinh luong cua
    // bundle da co trong REPORT.md (Python: SNR 24,44 dB, log-mel 0,9986).
    // O day chi kiem: do dai gan FP32, nang luong hop ly, envelope cung
    // dang chung (cung cau, cung nhip).
    final ref = File('/tmp/vieneu-engine-test.wav');
    if (await ref.exists()) {
      final refWav = _readWav(ref);
      final envA = _envelope(wav);
      final envB = _envelope(refWav);
      final corr = _envelopeCorr(envA, envB);
      final durRatio = wav.length / refWav.length;
      double rms(Float32List w) {
        var s = 0.0;
        for (final v in w) {
          s += v * v;
        }
        return math.sqrt(s / w.length);
      }

      final rmsRatio = rms(wav) / rms(refWav);
      // ignore: avoid_print
      print('INT8/FP16 vs FP32: envelope corr=${corr.toStringAsFixed(3)}, '
          'do dai x${durRatio.toStringAsFixed(3)}, '
          'RMS x${rmsRatio.toStringAsFixed(3)}');
      expect(corr, greaterThan(0.60));
      expect(durRatio, greaterThan(0.98));
      expect(durRatio, lessThan(1.02));
      expect(rmsRatio, greaterThan(0.7));
      expect(rmsRatio, lessThan(1.4));
    }
  });
}

/// Envelope nang luong: RMS moi cua 20ms (480 mau @ 24kHz).
List<double> _envelope(Float32List wav) {
  const win = 480;
  final n = (wav.length / win).ceil();
  final env = List<double>.filled(n, 0.0);
  for (var w = 0; w < n; w++) {
    var s = 0.0;
    final start = w * win;
    final end = math.min(start + win, wav.length);
    for (var i = start; i < end; i++) {
      s += wav[i] * wav[i];
    }
    env[w] = math.sqrt(s / (end - start));
  }
  return env;
}

/// Tuong quan Pearson giua 2 envelope (noi suy ve cung do dai).
double _envelopeCorr(List<double> a, List<double> b) {
  final n = math.max(a.length, b.length);
  double at(int i) => a[math.min((i * a.length / n).floor(), a.length - 1)];
  double bt(int i) => b[math.min((i * b.length / n).floor(), b.length - 1)];
  var ma = 0.0, mb = 0.0;
  for (var i = 0; i < n; i++) {
    ma += at(i);
    mb += bt(i);
  }
  ma /= n;
  mb /= n;
  var num = 0.0, da = 0.0, db = 0.0;
  for (var i = 0; i < n; i++) {
    final x = at(i) - ma, y = bt(i) - mb;
    num += x * y;
    da += x * x;
    db += y * y;
  }
  return num / math.sqrt(da * db);
}

Float32List _readWav(File f) {
  final d = f.readAsBytesSync();
  final n = (d.length - 44) ~/ 2;
  final bd = d.buffer.asByteData(44);
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    out[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
  }
  return out;
}

Future<void> _writeWav(File f, Float32List wav) async {
  final n = wav.length;
  final bytes = ByteData(44 + n * 2);
  void str(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      bytes.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  bytes.setUint32(4, 36 + n * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, 24000, Endian.little);
  bytes.setUint32(28, 24000 * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  str(36, 'data');
  bytes.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    bytes.setInt16(
        44 + i * 2, (wav[i].clamp(-1.0, 1.0) * 32767).toInt(), Endian.little);
  }
  await f.writeAsBytes(bytes.buffer.asUint8List());
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:doc_van_ban/services/vieneu_engine.dart';

/// Test end-to-end engine VieNeu Nano tren Linux (dung model FP32 goc).
/// Chay bang: flutter test test/vieneu_engine_test.dart
/// Can model FP32 tai cache HF + file giong JSON (doc truc tiep tu disk).
void main() {
  const modelDir =
      '/home/hatch/workspace/.cache/huggingface/hub/models--pnnbao-ump--VieNeu-TTS-v3-Nano/snapshots/aba295eb96a6fa6003ebe417cc1f2802a7adc1dc';
  const voicesJson =
      '/home/hatch/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json';

  test('synthesize 1 chunk bang giong Minh Quan',
      timeout: const Timeout(Duration(minutes: 10)), () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final engine = VieNeuEngine();
    await engine.load(modelDir: modelDir, threads: 4);
    expect(engine.isLoaded, isTrue);

    // Nap giong Minh Quan tu JSON.
    final raw = await File(voicesJson).readAsString();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final presets = data['presets'] as Map<String, dynamic>;
    final name =
        presets.containsKey('Minh Quân') ? 'Minh Quân' : presets.keys.first;
    final p = presets[name] as Map<String, dynamic>;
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

    // Phoneme da phonemize san bang sea-g2p cho "Xin chào, tôi là Minh Quân."
    const phonemes = 'sˈin tʃˈaː2w, t̪ˈoj lˌaː2 mˈiɲ kwˈən.';
    final wav = await engine.synthesizeChunk(
      phonemes,
      spk,
      style,
      steps: 16, // giong REPORT (16 buoc)
      cfg: 3.0,
      seed: 42, // co dinh de so sanh duoc voi ban INT8/FP16
    );
    // ignore: avoid_print
    print('WAV: ${wav.length} samples '
        '(${(wav.length / 24000).toStringAsFixed(2)}s), '
        'max=${wav.map((e) => e.abs()).reduce((a, b) => a > b ? a : b).toStringAsFixed(3)}');
    expect(wav.isNotEmpty, isTrue);
    expect(wav.length, greaterThan(24000)); // > 1s audio
    // Ghi file de nghe kiem tra bang tay neu can.
    final out = File('/tmp/vieneu-engine-test.wav');
    await _writeWav(out, wav);
    // ignore: avoid_print
    print('Wrote ${out.path}');
    engine.dispose();
  });
}

Future<void> _writeWav(File f, Float32List samples) async {
  final pcm = Int16List(samples.length);
  for (var i = 0; i < samples.length; i++) {
    final v = samples[i].clamp(-1.0, 1.0);
    pcm[i] = (v * 32767).round();
  }
  final dataSize = pcm.length * 2;
  final b = BytesBuilder();
  b.add(_ascii('RIFF'));
  b.add(_u32(36 + dataSize));
  b.add(_ascii('WAVE'));
  b.add(_ascii('fmt '));
  b.add(_u32(16));
  b.add(_u16(1));
  b.add(_u16(1));
  b.add(_u32(24000));
  b.add(_u32(24000 * 2));
  b.add(_u16(2));
  b.add(_u16(16));
  b.add(_ascii('data'));
  b.add(_u32(dataSize));
  b.add(pcm.buffer.asUint8List());
  await f.writeAsBytes(b.toBytes());
}

Uint8List _ascii(String s) => Uint8List.fromList(s.codeUnits);
Uint8List _u16(int v) {
  final d = ByteData(2)..setUint16(0, v, Endian.little);
  return d.buffer.asUint8List();
}

Uint8List _u32(int v) {
  final d = ByteData(4)..setUint32(0, v, Endian.little);
  return d.buffer.asUint8List();
}

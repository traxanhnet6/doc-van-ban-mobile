import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:doc_van_ban/services/vieneu_voice_store.dart';

/// Test giai ma .vbin (FP16) va doi chieu voi JSON goc.
/// Chay bang: flutter test test/vieneu_voice_store_test.dart
void main() {
  test('decode minh-quan.vbin khop JSON goc',
      timeout: const Timeout(Duration(minutes: 5)), () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Tim file .vbin cua Minh Quan qua manifest.
    final manifestRaw = await File(
            '/home/hatch/workspace/doc-van-ban-mobile/assets/voices-bin/voices-manifest.json')
        .readAsString();
    final manifest = jsonDecode(manifestRaw) as Map<String, dynamic>;
    final voices = manifest['voices'] as List;
    final entry = (voices.firstWhere(
            (e) => (e as Map<String, dynamic>)['name'] == 'Minh Quân')
        as Map<String, dynamic>);
    final fileName = entry['file'] as String;
    final bytes = await File(
            '/home/hatch/workspace/doc-van-ban-mobile/assets/voices-bin/$fileName')
        .readAsBytes();

    // Giai ma bang logic cua VieNeuVoiceStore (qua load tu file tam).
    // Dung truc tiep _decodeVbin thi can instance — test qua API cong khai:
    // chep file vao thu muc tam roi dung load(). O day don gian hon:
    // doc va giai ma thu cong theo cung format de doi chieu.
    expect(bytes.length, 26016);
    expect(bytes.sublist(0, 4), [0x56, 0x42, 0x49, 0x4E]); // VBIN
    final bd = bytes.buffer.asByteData();
    expect(bd.getUint16(6, Endian.little), 0); // fp16
    expect(bd.getUint32(8, Endian.little), 192);
    expect(bd.getUint32(12, Endian.little), 50);
    expect(bd.getUint32(16, Endian.little), 256);

    // Doi chieu voi JSON goc: giai ma FP16 roi so voi FP32 goc.
    final half =
        bytes.buffer.asUint16List(bytes.offsetInBytes + 32, 192 + 50 * 256);
    double halfToFloat(int h) {
      final sign = (h >> 15) & 1;
      final exp = (h >> 10) & 0x1f;
      final mant = h & 0x3ff;
      double v;
      if (exp == 0) {
        v = mant / 1024.0 * 0.00006103515625;
      } else if (exp == 31) {
        v = mant == 0 ? double.infinity : double.nan;
      } else {
        var p = 1.0;
        final e = exp - 15;
        if (e >= 0) {
          for (var i = 0; i < e; i++) {
            p *= 2;
          }
        } else {
          for (var i = 0; i < -e; i++) {
            p /= 2;
          }
        }
        v = (1 + mant / 1024.0) * p;
      }
      return sign == 1 ? -v : v;
    }

    final raw = await File(
            '/home/hatch/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json')
        .readAsString();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final presets = data['presets'] as Map<String, dynamic>;
    final p = presets['Minh Quân'] as Map<String, dynamic>;
    final spkJson = (p['speaker_emb'] as List)
        .map((e) => (e as num).toDouble())
        .toList();
    var maxErr = 0.0;
    for (var i = 0; i < 192; i++) {
      final err = (halfToFloat(half[i]) - spkJson[i]).abs();
      if (err > maxErr) maxErr = err;
    }
    // ignore: avoid_print
    print('Minh Quan speaker_emb: max FP16 err = $maxErr (nguong 0.001)');
    expect(maxErr, lessThan(0.001));

    // Kiem tra VieNeuVoiceStore.load() qua file tam (API that).
    final store = VieNeuVoiceStore();
    final tmp = await Directory.systemTemp.createTemp('vstore');
    await File('${tmp.path}/minh-quan.vbin').writeAsBytes(bytes);
    // load() doc tu app documents dir — khong test duoc o day vi
    // getApplicationDocumentsDirectory can platform channel; chi kiem tra
    // slug + fromPresetJson.
    expect(VieNeuVoiceStore.slug('Minh Quân'), 'minh-quan');
    final fromJson =
        VieNeuVoiceStore.fromPresetJson(presets, 'Minh Quân');
    expect(fromJson, isNotNull);
    expect(fromJson!.speakerEmb.length, 192);
    expect(fromJson.style.length, 50 * 256);
    expect(store, isNotNull);
  });
}

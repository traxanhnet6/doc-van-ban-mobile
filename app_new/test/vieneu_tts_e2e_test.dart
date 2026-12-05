import 'dart:io';
import 'dart:typed_data';

import 'package:doc_van_ban/models/intonation.dart';
import 'package:doc_van_ban/services/vietnamese_g2p.dart';
import 'package:doc_van_ban/services/vieneu_tts_service.dart';
import 'package:doc_van_ban/services/vieneu_voice_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Test end-to-end: van ban tieng Viet THO → G2P Dart → VieNeuTtsService
/// (engine bundle mobile) → waveform. Day la chuoi day du ma app dung
/// khi doc trong man hinh Doc (khong mock G2P, khong mock engine).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('doc cau tieng Viet bang giong Minh Quan (bundle mobile)', () async {
    final g2p = VietnameseG2p();
    final svc = VieNeuTtsService(
      phonemize: g2p.phonemize,
      modelDirOverride:
          '/home/hatch/workspace/doc-van-ban-mobile/models/vieneu-nano-int8',
    );
    expect(await svc.init(), isTrue, reason: 'model bundle phai load duoc');

    final store = VieNeuVoiceStore();
    final voice = await store.load('Minh Quân');
    expect(voice, isNotNull, reason: 'giong Minh Quan ship san phai co');

    const tone = Intonation(
      id: 'hoi-thoai',
      name: 'Hoi thoai',
      desc: '',
      rate: 1.0,
      pitch: 1.0,
      volume: 1.0,
    );

    // Cau 1: cau chao don gian.
    final wav1 = await svc.synthesize(
        'Xin chào, tôi là Minh Quân.', voice!, tone);
    print('cau 1: ${wav1.length} mau = '
        '${(wav1.length / 24000).toStringAsFixed(2)}s, '
        'peak=${_peak(wav1).toStringAsFixed(3)}');
    expect(wav1.length, greaterThan(24000)); // > 1s am thanh that
    expect(_peak(wav1), greaterThan(0.05));
    expect(_peak(wav1), lessThanOrEqualTo(1.0));

    // Cau 2: co so + ngay thang (luyen normalizer) + dau cau.
    final wav2 = await svc.synthesize(
        'Hôm nay là ngày 6 tháng 12 năm 2026, nhiệt độ 25 độ, trời đẹp.',
        voice,
        tone);
    print('cau 2: ${wav2.length} mau = '
        '${(wav2.length / 24000).toStringAsFixed(2)}s, '
        'peak=${_peak(wav2).toStringAsFixed(3)}');
    expect(wav2.length, greaterThan(24000 * 2));
    expect(_peak(wav2), greaterThan(0.05));

    // Xuat file WAV that.
    const outPath = '/tmp/vieneu-e2e-test.wav';
    final written =
        await svc.synthesizeToFile('Xin chào các bạn.', 'Minh Quân', tone, outPath);
    expect(await File(written).exists(), isTrue);
    expect(await File(written).length(), greaterThan(1000));
    print('da ghi file: $written');

    await svc.dispose();
  }, timeout: const Timeout(Duration(minutes: 10)));
}

double _peak(Float32List wav) {
  var p = 0.0;
  for (final v in wav) {
    final a = v.abs();
    if (a > p) p = a;
  }
  return p;
}

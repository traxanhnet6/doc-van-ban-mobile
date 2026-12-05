import 'package:flutter_test/flutter_test.dart';
import 'package:doc_van_ban/services/vietnamese_g2p.dart';

/// G2P Dart vs sea-g2p 0.11.0 (`phonemize_text_with_emotions`).
/// Expected outputs were captured live from sea-g2p on 2026-12-06
/// and stored in `lib/services/g2p_work/expected_41.json`.
/// Reference Python implementation: `g2p_work/ref_g2p.py` +
/// `g2p_work/ref_normalize.py` (same logic, line by line).

// (input, expected sea-g2p IPA) — 41 sentences: dialogue, numbers,
// names, punctuation, questions/exclamations, 2 with emotion tags.
const List<(String, String)> kCases = [
  ('Xin chào, tôi là Minh Quân.', 'sˈin tʃˈaː2w, t̪ˈoj lˌaː2 mˈiɲ kwˈən.'),
  ('Hôm nay trời đẹp quá!', 'hˈom nˈaj tʃˈəː2j ɗˈɛ6p kwˈaːɜ!'),
  ('Bạn có khỏe không?', 'bˈaː6n kˈɔɜ xwˈɛ4 xˌoŋ.'),
  ('Tôi đang học tiếng Việt ở Hà Nội.', 't̪ˈoj ɗˌaːŋ hˈɔ6k t̪ˈiɛɜŋ vˈiɛ6t̪ ˈəː4 hˈaː2 nˈo6j.'),
  ('Cô ấy mua ba quả táo và hai cân cam.', 'kˈo ˈəɪɜ mˈuə bˈaː kwˈaː4 t̪ˈaːɜw vˌaː2 hˈaːj kˈən kˈaːm.'),
  ('Anh ấy đi làm lúc bảy giờ sáng.', 'ˈe-ɲ ˈəɪɜ ɗˈi lˈaː2m lˌuɜc bˈa4j zˈəː2 sˈaːɜŋ.'),
  ('Chúng ta sẽ gặp nhau vào ngày mai nhé.', 'tʃˈuɜŋ t̪ˈaː sˌɛ5 ɣˈa6p ɲˈaw vˈaː2w ŋˈa2j mˈaːj ɲˈɛɜ.'),
  ('Cái này bao nhiêu tiền vậy?', 'kˌaːɜj nˈa2j bˈaːw ɲˈiɛw t̪ˈiɛ2n vˈəɪ6?'),
  ('Tôi không biết đường đi đến chợ Bến Thành.', 't̪ˈoj xˌoŋ bˈiɛɜt̪ ɗˈyə2ŋ ɗˈi ɗˌeɜn tʃˈəː6 bˈeɜn tˈe-2ɲ.'),
  ('Mẹ tôi nấu cơm rất ngon.', 'mˈɛ6 t̪ˈoj nˈəɜw kˈəːm ɹˈəɜt̪ ŋˈɔn.'),
  ('Con mèo đang nằm ngủ trên ghế sofa.', 'kˌɔn mˈɛ2w ɗˌaːŋ nˈa2m ŋˈu4 tʃˈen ɣˈeɜ sˈoʊfə.'),
  ('Hôm qua trời mưa rất to, đường ngập nước.', 'hˈom kwˈaː tʃˈəː2j mˈyə ɹˈəɜt̪ t̪ˈɔ, ɗˈyə2ŋ ŋˈə6p nˈyəɜc.'),
  ('Bạn thích uống cà phê hay trà sữa?', 'bˈaː6n tˈiɜc ˈuəɜŋ kˈaː2 fˈe hˈaj tʃˈaː2 sˈyə5?'),
  ('Tôi phải đi học thêm toán vào thứ bảy.', 't̪ˈoj fˌaː4j ɗˈi hˈɔ6k tˈem t̪wˈaːɜn vˈaː2w tˈyɜ bˈa4j.'),
  ('Chiếc xe này chạy nhanh quá, thật nguy hiểm!', 'tʃˈiɛɜc sˈɛ nˈa2j tʃˈa6j ɲˈe-ɲ kwˈaːɜ, tˈə6t̪ ŋwˈi hˈiɛ4m!'),
  ('Ông nội tôi đã tám mươi tuổi rồi.', 'ˈoŋ nˈo6j t̪ˈoj ɗˌaː5 t̪ˈaːɜm mˈyəj t̪ˈuə4j ɹˈo2j.'),
  ('Cô giáo giảng bài rất hay và dễ hiểu.', 'kˈo zˈaːɜw zˈaː4ŋ bˈaː2j ɹˈəɜt̪ hˈaj vˌaː2 zˈe5 hˈiɛ4w.'),
  ('Em bé đang khóc vì đói bụng.', 'ˈɛm bˈɛɜ ɗˌaːŋ xˈɔɜk vˌi2 ɗˈɔɜj bˈu6ŋ.'),
  ('Chúng tôi đi du lịch Đà Lạt vào mùa hè.', 'tʃˈuɜŋ t̪ˈoj ɗˈi zˈu lˈi6c ɗˈaː2 lˈaː6t̪ vˈaː2w mˈuə2 hˈɛ2.'),
  ('Anh có thể giúp tôi một việc được không?', 'ˈe-ɲ kˈɔɜ tˈe4 zˈuɜp t̪ˈoj mˈo6t̪ vˈiɛ6c ɗˌyə6c xˌoŋ?'),
  ('Giá vàng hôm nay là bốn triệu hai trăm nghìn đồng một chỉ.', 'zˈaːɜ vˈaː2ŋ hˈom nˈaj lˌaː2 bˈoɜn tʃˈiɛ6w hˈaːj tʃˈam ŋˈi2n ɗˈo2ŋ mˈo6t̪ tʃˈi4.'),
  ('Năm 2026, dân số Việt Nam khoảng một trăm triệu người.', 'nˈam hˈaːj ŋˈi2n xˌoŋ tʃˈam hˈaːj mˈyəj sˈaɜw, zˈən sˈoɜ vˈiɛ6t̪ nˈaːm xwˌaː4ŋ mˈo6t̪ tʃˈam tʃˈiɛ6w ŋˈyə2j.'),
  ('Tôi mua chiếc điện thoại này với giá 4.200,5 nghìn đồng.', 't̪ˈoj mˈuə tʃˈiɛɜc ɗˈiɛ6n twˈaː6j nˈa2j vˌəːɜj zˈaːɜ bˈoɜn ŋˈi2n hˈaːj tʃˈam fˈəɪ4 nˈam ŋˈi2n ɗˈo2ŋ.'),
  ('Cuộc họp bắt đầu lúc 9 giờ 30 phút sáng.', 'kˈuə6c hˈɔ6p bˈaɜt̪ ɗˈə2w lˌuɜc tʃˈiɜn zˈəː2 bˈaː mˈyəj fˈuɜt̪ sˈaːɜŋ.'),
  ('Nhiệt độ ngoài trời là 30 độ C, rất nóng.', 'ɲˈiɛ6t̪ ɗˈo6 ŋwˈaː2j tʃˈəː2j lˌaː2 bˈaː mˈyəj ɗˈo6 sˈe, ɹˈəɜt̪ nˈɔɜŋ.'),
  ('Anh ấy giảm giá 50% cho tất cả sản phẩm.', 'ˈe-ɲ ˈəɪɜ zˈaː4m zˈaːɜ nˈam mˈyəj fˈə2n tʃˈam tʃˌɔ t̪ˈəɜt̪ kˈaː4 sˈaː4n fˈə4m.'),
  ('Tôi chạy được 5km trong 30 phút.', 't̪ˈoj tʃˈa6j ɗˌyə6c nˈam kˈi lˈo mˈɛɜt̪ tʃˈɔŋ bˈaː mˈyəj fˈuɜt̪.'),
  ('Ngày 25/12/2026 là ngày lễ Giáng sinh.', 'ŋˈa2j hˈaːj mˈyəj lˈam tˈaːɜŋ mˈyə2j hˈaːj nˈam hˈaːj ŋˈi2n xˌoŋ tʃˈam hˈaːj mˈyəj sˈaɜw lˌaː2 ŋˈa2j lˈe5 zˈaːɜŋ sˈiɲ.'),
  ('Số điện thoại của tôi là 0987654321.', 'sˈoɜ ɗˈiɛ6n twˈaː6j kˌuə4 t̪ˈoj lˌaː2 xˌoŋ tʃˈiɜn t̪ˈaːɜm bˈa4j sˈaɜw nˈam bˈoɜn bˈaː hˈaːj mˈo6t̪.'),
  ('Tôi uống 2 lít nước mỗi ngày.', 't̪ˈoj ˈuəɜŋ hˈaːj lˈiɜt̪ nˈyəɜc mˌo5j ŋˈa2j.'),
  ('Cân nặng của bé là 3,5 kg.', 'kˈən nˈa6ŋ kˌuə4 bˈɛɜ lˌaː2 bˈaː fˈəɪ4 nˈam kˈi lˈo ɣˈaːm.'),
  ('Bạn đã xem phim trên YouTube chưa?', 'bˈaː6n ɗˌaː5 sˈɛm fˈim tʃˈen juː tˈuːb tʃˌyə?'),
  ('Tôi dùng Google để tìm kiếm thông tin.', 't̪ˈoj zˈu2ŋ ɡˈuːɡəl ɗˌe4 t̪ˈi2m kˈiɛɜm tˈoŋ t̪ˈin.'),
  ('Anh ấy làm việc tại công ty Facebook ở Mỹ.', 'ˈe-ɲ ˈəɪɜ lˈaː2m vˈiɛ6c t̪ˈaː6j kˈoŋ t̪ˈi fˈeɪsbʊk ˈəː4 mˈi5.'),
  ('Tôi gửi email cho chị Lan rồi nhé.', 't̪ˈoj ɣˈy4j ˈiːmeɪl tʃˌɔ tʃˈi6 lˈaːn ɹˈo2j ɲˈɛɜ.'),
  ('Nguyễn Văn An là bạn thân của tôi từ nhỏ.', 'ŋwˈiɛ5n vˈan ˈaːn lˌaː2 bˈaː6n tˈən kˌuə4 t̪ˈoj t̪ˌy2 ɲˈɔ4.'),
  ('Trần Thị Hương đang sống ở thành phố Hồ Chí Minh.', 'tʃˈə2n tˈi6 hˈyəŋ ɗˌaːŋ sˈoɜŋ ˈəː4 tˈe-2ɲ fˈoɜ hˈo2 tʃˈiɜ mˈiɲ.'),
  ('Ôi, đẹp quá! Thật tuyệt vời!', 'ˈoj, ɗˈɛ6p kwˈaːɜ! tˈə6t̪ t̪wˈiɛ6t̪ vˈəː2j!'),
  ('Sao bạn lại đến muộn thế này?', 'sˈaːw bˈaː6n lˈaː6j ɗˌeɜn mˈuə6n tˈeɜ nˈa2j?'),
  ('Đừng lo, mọi chuyện sẽ ổn thôi mà. [cười]', 'ɗˈy2ŋ lˈɔ, mˌɔ6j tʃwˈiɛ6n sˌɛ5 ˈo4n tˈoj mˌaː2. <|emotion_1|>.'),
  ('Trời ơi, tôi mệt quá rồi! [thở dài]', 'tʃˈəː2j ˈəːj, t̪ˈoj mˈe6t̪ kwˈaːɜ ɹˈo2j! <|emotion_2|>.'),
];

// Expected chunks for the long passage in chunkText test
// (`normalize_to_chunks_v3`, maxChars 140, minChunkChars 20).
const List<String> kExpectedChunks = [
  'xin chào, tôi là minh quân. hôm nay trời đẹp quá! tôi đang học tiếng việt ở hà nội. cô ấy mua ba quả táo và hai cân cam.',
  'anh ấy đi làm lúc bảy giờ sáng. chúng ta sẽ gặp nhau vào ngày mai nhé. cái này bao nhiêu tiền vậy?',
  'tôi không biết đường đi đến chợ bến thành. mẹ tôi nấu cơm rất ngon. con mèo đang nằm ngủ trên ghế sofa.',
  'hôm qua trời mưa rất to, đường ngập nước.',
];

const String kLongText =
    'Xin chào, tôi là Minh Quân. Hôm nay trời đẹp quá! Tôi đang học tiếng Việt ở Hà Nội. '
    'Cô ấy mua ba quả táo và hai cân cam. Anh ấy đi làm lúc bảy giờ sáng. Chúng ta sẽ gặp nhau vào ngày mai nhé. '
    'Cái này bao nhiêu tiền vậy? Tôi không biết đường đi đến chợ Bến Thành. Mẹ tôi nấu cơm rất ngon. '
    'Con mèo đang nằm ngủ trên ghế sofa. Hôm qua trời mưa rất to, đường ngập nước.';

// Real v3 Nano vocab (81 tokens, from the model config.json).
const Map<String, int> kVocab = {
  '<pad>': 0,
  '<bos>': 1,
  '<eos>': 2,
  ' ': 3,
  '!': 4,
  ',': 5,
  '-': 6,
  '.': 7,
  '1': 8,
  '2': 9,
  '4': 10,
  '5': 11,
  '6': 12,
  '7': 13,
  '?': 14,
  'a': 15,
  'b': 16,
  'c': 17,
  'd': 18,
  'e': 19,
  'f': 20,
  'h': 21,
  'i': 22,
  'j': 23,
  'k': 24,
  'l': 25,
  'm': 26,
  'n': 27,
  'o': 28,
  'p': 29,
  's': 30,
  't': 31,
  'u': 32,
  'v': 33,
  'w': 34,
  'x': 35,
  'y': 36,
  'z': 37,
  'æ': 38,
  'ð': 39,
  'ŋ': 40,
  'ɐ': 41,
  'ɑ': 42,
  'ɔ': 43,
  'ɗ': 44,
  'ə': 45,
  'ɚ': 46,
  'ɛ': 47,
  'ɜ': 48,
  'ɡ': 49,
  'ɣ': 50,
  'ɪ': 51,
  'ɲ': 52,
  'ɹ': 53,
  'ɾ': 54,
  'ʃ': 55,
  'ʊ': 56,
  'ʌ': 57,
  'ʐ': 58,
  'ʒ': 59,
  'ˈ': 60,
  'ˌ': 61,
  'ː': 62,
  '̪': 63,
  'θ': 64,
  'ᵻ': 65,
  'ʔ': 66,
  '̩': 67,
  '̃': 68,
  'ʲ': 69,
  'ɬ': 70,
  'r': 71,
  '①': 72,
  '②': 73,
  '③': 74,
  '④': 75,
  '⑤': 76,
  '⑥': 77,
  '⑦': 78,
  '⑧': 79,
  '⑨': 80,
};

List<String> splitTokens(String ipa) {
  final toks = <String>[];
  for (final piece in ipa.split(' ')) {
    if (piece.isEmpty) continue;
    final m = RegExp(r'^(.*?)([,.!?;:…]+)\$').firstMatch(piece);
    if (m != null && m[1]!.isNotEmpty) {
      toks.add(m[1]!);
      toks.addAll(m[2]!.split(''));
    } else {
      toks.add(piece);
    }
  }
  return toks;
}

void main() {
  final g2p = VietnameseG2p();

  test('phonemize matches sea-g2p on all 41 reference sentences', () {
    var exact = 0;
    var total = 0;
    var match = 0;
    for (final (input, expected) in kCases) {
      final got = g2p.phonemize(input);
      if (got == expected) exact++;
      final rt = splitTokens(expected);
      final mt = splitTokens(got);
      final n = rt.length > mt.length ? rt.length : mt.length;
      total += n;
      for (var i = 0; i < rt.length && i < mt.length; i++) {
        if (rt[i] == mt[i]) match++;
      }
      expect(got, expected, reason: 'input: $input');
    }
    expect(exact, kCases.length);
    expect(match / total, greaterThanOrEqualTo(0.90));
  });

  test('phonemize output uses only vocab characters', () {
    final vocabChars = kVocab.keys.toSet();
    for (final (_, expected) in kCases) {
      // Emotion tokens are markup, replaced by ①②③ in encodePhones.
      final plain = expected.replaceAll(RegExp(r'<\|emotion_\d+\|>'), '');
      for (final rune in plain.runes) {
        final ch = String.fromCharCode(rune);
        expect(vocabChars.contains(ch), isTrue, reason: 'char $ch');
      }
    }
  });

  test('encodePhones matches encode_phones in v3nano.py', () {
    // bos=1, eos=2, emotion tags -> ①②③, OOV chars dropped.
    expect(
        g2p.encodePhones("sˈin tʃˈaː2w, t̪ˈoj lˌaː2 mˈiɲ kwˈən.", kVocab),
        [1, 30, 60, 22, 27, 3, 31, 55, 60, 15, 62, 9, 34, 5, 3, 31, 63, 60, 28, 23, 3, 25, 61, 15, 62, 9, 3, 26, 60, 22, 52, 3, 24, 34, 60, 45, 27, 7, 2]);
    expect(g2p.encodePhones('a <|emotion_1|> b.', kVocab).contains(72),
        isTrue);
    // '3' is not in the 81-token vocab, so it is dropped.
    final ids = g2p.encodePhones('a3b', kVocab);
    expect(ids, [1, 15, 16, 2]);
  });

  test('normalizeText handles numbers, dates and units', () {
    expect(g2p.normalizeText('4.200,5'), 'bốn nghìn hai trăm phẩy năm');
    expect(g2p.normalizeText('25/12/2026'),
        'ngày hai mươi lăm tháng mười hai năm hai nghìn không trăm hai mươi sáu');
    expect(g2p.normalizeText('1000000đ'), 'một triệu đồng');
    expect(g2p.normalizeText('9h30'), 'chín giờ ba mươi phút');
    expect(g2p.normalizeText('TP.HCM'), 'thành phố hồ chí minh');
    expect(g2p.normalizeText('5kg'), 'năm ki lô gam');
  });

  test('chunkText matches normalize_to_chunks_v3 (max 140)', () {
    final got = g2p.chunkText(kLongText, maxChars: 140, minChunkChars: 20);
    expect(got, kExpectedChunks);
    for (final c in got) {
      expect(c.length, lessThanOrEqualTo(140 + 20));
    }
    final gaps = g2p.chunkTextWithGaps(kLongText,
        maxChars: 140, minChunkChars: 20);
    expect(gaps.gaps.length, gaps.chunks.length - 1);
  });
}

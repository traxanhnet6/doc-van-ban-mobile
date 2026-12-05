import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Ket qua phan tich chat luong 1 ban thu am.
class RecordingQuality {
  /// Thoi luong (giay).
  final double seconds;

  /// Tan so lay mau (Hz).
  final int sampleRate;

  /// Muc RMS trung binh (0..1). Ly tuong: 0,05–0,3 (noi ro, khong qua nho).
  final double rms;

  /// Dinh cao nhat (0..1). Gan 1.0 = de bi vo tieng.
  final double peak;

  /// % mau bi cat dinh (>= 0,99). > 1% la qua to / re.
  final double clippingPercent;

  /// Ti le khoang lang (RMS cua < 10% RMS trung binh). Cao = noi ngat quang
  /// hoac it noi; thap = noi lien tuc.
  final double silenceRatio;

  /// Uoc luong do on nen: RMS cua 10% khoang on ao nhat (cang thap cang sach).
  final double noiseFloor;

  const RecordingQuality({
    required this.seconds,
    required this.sampleRate,
    required this.rms,
    required this.peak,
    required this.clippingPercent,
    required this.silenceRatio,
    required this.noiseFloor,
  });

  /// VieNeu enroll can it nhat 5s (style lay tu 5s dau). Khuyen 10–30s.
  bool get longEnough => seconds >= 5.0;
  bool get idealLength => seconds >= 10.0 && seconds <= 30.0;
  bool get levelOk => rms >= 0.03 && rms <= 0.5 && clippingPercent < 1.0;
  bool get isGood => longEnough && levelOk;

  String get verdict {
    if (!longEnough) return 'Qua ngan — can it nhat 5 giay (khuyen 10–30s).';
    if (clippingPercent >= 1.0) {
      return 'Bi vo tieng (${clippingPercent.toStringAsFixed(1)}% mau cat dinh) — thu lai nho tieng hon / de mic xa hon.';
    }
    if (rms < 0.03) return 'Tieng qua nho — thu lai to hon / de mic gan hon.';
    if (rms > 0.5) return 'Tieng qua to — thu lai nho hon.';
    if (noiseFloor > 0.05) return 'On nen kha lon — thu lai o cho yen tinh hon.';
    if (!idealLength) return 'Tam duoc — nen thu 10–30s de giong on dinh hon.';
    return 'Tot — du dieu kien enroll giong.';
  }

  Map<String, dynamic> toJson() => {
        'seconds': seconds,
        'sampleRate': sampleRate,
        'rms': rms,
        'peak': peak,
        'clippingPercent': clippingPercent,
        'silenceRatio': silenceRatio,
        'noiseFloor': noiseFloor,
      };

  factory RecordingQuality.fromJson(Map<String, dynamic> j) =>
      RecordingQuality(
        seconds: (j['seconds'] as num).toDouble(),
        sampleRate: (j['sampleRate'] as num).toInt(),
        rms: (j['rms'] as num).toDouble(),
        peak: (j['peak'] as num).toDouble(),
        clippingPercent: (j['clippingPercent'] as num).toDouble(),
        silenceRatio: (j['silenceRatio'] as num).toDouble(),
        noiseFloor: (j['noiseFloor'] as num).toDouble(),
      );
}

/// 1 ban thu am giong da luu (cho enroll).
class VoiceRecording {
  final String name; // ten giong nguoi dung dat
  final String slug; // ten thu muc
  final String sampleText; // cau mau da doc
  final String wavPath; // duong dan file reference.wav
  final DateTime createdAt;
  final RecordingQuality quality;

  /// Da enroll thanh .vbin chua (co file <slug>.vbin trong thu muc voices)?
  final bool enrolled;

  const VoiceRecording({
    required this.name,
    required this.slug,
    required this.sampleText,
    required this.wavPath,
    required this.createdAt,
    required this.quality,
    required this.enrolled,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'slug': slug,
        'sampleText': sampleText,
        'wavPath': wavPath,
        'createdAt': createdAt.toIso8601String(),
        'quality': quality.toJson(),
        'enrolled': enrolled,
      };

  factory VoiceRecording.fromJson(Map<String, dynamic> j) =>
      VoiceRecording(
        name: j['name'] as String,
        slug: j['slug'] as String,
        sampleText: j['sampleText'] as String? ?? '',
        wavPath: j['wavPath'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        quality: RecordingQuality.fromJson(
            j['quality'] as Map<String, dynamic>),
        enrolled: j['enrolled'] as bool? ?? false,
      );
}

/// Thu am giong bang micro + luu ban thu de enroll thanh giong VieNeu.
///
/// Luong lam viec:
/// 1. [startRecording] (WAV 44,1 kHz mono) → nguoi dung doc cau mau.
/// 2. [stopRecording] → file WAV tam.
/// 3. [analyze] → chat luong (do dai, muc tieng, do on, vo tieng).
/// 4. [saveRecording] → luu vao documents/voices/recordings/<slug>/
///    (reference.wav + meta.json).
/// 5. Enroll: HIEN TAI can lam tren PC (xem tools/enroll-recorded-voice.py)
///    vi app chua nhung 4 graph clone (speaker/codec/reference encoder +
///    denoiser, ~129 MB) va chua port duoc buoc tinh fbank 80-mel Kaldi
///    + resample soxr sang Dart. Sau khi enroll tren PC, file .vbin duoc
///    nhap lai vao app (xem [importEnrolledVoice]).
class VoiceRecorder {
  final AudioRecorder _recorder = AudioRecorder();
  String? _tmpPath;

  /// Kiem tra + xin quyen micro. Tra false neu bi tu choi.
  Future<bool> ensurePermission() async {
    return _recorder.hasPermission();
  }

  bool get isRecording => _isRecording;
  bool _isRecording = false;

  /// Bat dau thu (WAV 44,1 kHz mono). Tra false neu khong co quyen.
  Future<bool> startRecording() async {
    if (!await ensurePermission()) return false;
    final tmp = await getTemporaryDirectory();
    _tmpPath =
        '${tmp.path}/voice-record-${DateTime.now().millisecondsSinceEpoch}.wav';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 44100,
        numChannels: 1,
      ),
      path: _tmpPath!,
    );
    _isRecording = true;
    return true;
  }

  /// Dung thu. Tra ve duong dan file WAV tam (null neu khong co ban thu).
  Future<String?> stopRecording() async {
    if (!_isRecording) return _tmpPath;
    final path = await _recorder.stop();
    _isRecording = false;
    _tmpPath = path ?? _tmpPath;
    return _tmpPath;
  }

  Future<void> dispose() async {
    _recorder.dispose();
  }

  /// Thu muc chua cac ban thu (documents/voices/recordings).
  Future<Directory> get recordingsDir async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/voices/recordings');
    await dir.create(recursive: true);
    return dir;
  }

  /// Thu muc giong (documents/voices) — noi dat file .vbin da enroll.
  Future<Directory> get voicesDir async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/voices');
    await dir.create(recursive: true);
    return dir;
  }

  /// Phan tich chat luong file WAV (PCM 16-bit mono).
  /// Doc header WAV roi tinh RMS/peak/clipping/noise tren mau PCM.
  static Future<RecordingQuality> analyze(String wavPath) async {
    final bytes = await File(wavPath).readAsBytes();
    final pcm = _readPcm16(bytes);
    final sampleRate = _readSampleRate(bytes);
    final seconds = pcm.isEmpty ? 0.0 : pcm.length / sampleRate;
    if (pcm.isEmpty) {
      return const RecordingQuality(
        seconds: 0,
        sampleRate: 44100,
        rms: 0,
        peak: 0,
        clippingPercent: 0,
        silenceRatio: 1,
        noiseFloor: 0,
      );
    }
    var sumSq = 0.0;
    var peak = 0.0;
    var clipped = 0;
    for (final s in pcm) {
      final v = s.abs() / 32768.0;
      sumSq += v * v;
      if (v > peak) peak = v;
      if (v >= 0.99) clipped++;
    }
    final rms = math.sqrt(sumSq / pcm.length);
    final clipping = clipped / pcm.length * 100.0;
    // Ti le lang + noise floor theo cua 20ms.
    const win = 882; // 20ms @ 44,1 kHz
    final nWin = (pcm.length / win).floor();
    var silent = 0;
    final winRms = <double>[];
    for (var w = 0; w < nWin; w++) {
      var s = 0.0;
      for (var i = w * win; i < (w + 1) * win; i++) {
        final v = pcm[i].abs() / 32768.0;
        s += v * v;
      }
      final r = math.sqrt(s / win);
      winRms.add(r);
      if (r < rms * 0.1) silent++;
    }
    winRms.sort();
    final noiseFloor = winRms.isEmpty
        ? 0.0
        : winRms
                .sublist(0, math.max(1, (winRms.length * 0.1).floor()))
                .reduce((a, b) => a + b) /
            math.max(1, (winRms.length * 0.1).floor());
    return RecordingQuality(
      seconds: seconds,
      sampleRate: sampleRate,
      rms: rms,
      peak: peak,
      clippingPercent: clipping,
      silenceRatio: nWin == 0 ? 1.0 : silent / nWin,
      noiseFloor: noiseFloor,
    );
  }

  /// Luu ban thu: copy WAV + ghi meta.json. Tra ve VoiceRecording.
  Future<VoiceRecording> saveRecording({
    required String name,
    required String sampleText,
    required String wavPath,
    required RecordingQuality quality,
  }) async {
    final slug = _slugify(name);
    final dir = await recordingsDir;
    final recDir = Directory('${dir.path}/$slug');
    await recDir.create(recursive: true);
    final wavDest = File('${recDir.path}/reference.wav');
    await File(wavPath).copy(wavDest.path);
    final rec = VoiceRecording(
      name: name,
      slug: slug,
      sampleText: sampleText,
      wavPath: wavDest.path,
      createdAt: DateTime.now(),
      quality: quality,
      enrolled: false,
    );
    await File('${recDir.path}/meta.json')
        .writeAsString(jsonEncode(rec.toJson()));
    return rec;
  }

  /// Danh sach cac ban thu da luu (moi nhat truoc).
  Future<List<VoiceRecording>> listRecordings() async {
    final dir = await recordingsDir;
    final out = <VoiceRecording>[];
    if (!await dir.exists()) return out;
    await for (final e in dir.list()) {
      if (e is! Directory) continue;
      final meta = File('${e.path}/meta.json');
      if (!await meta.exists()) continue;
      try {
        final rec = VoiceRecording.fromJson(
            jsonDecode(await meta.readAsString()) as Map<String, dynamic>);
        // Cap nhat trang thai enrolled: co file .vbin cung slug chua?
        final vbin =
            File('${(await voicesDir).path}/${rec.slug}.vbin');
        out.add(VoiceRecording(
          name: rec.name,
          slug: rec.slug,
          sampleText: rec.sampleText,
          wavPath: rec.wavPath,
          createdAt: rec.createdAt,
          quality: rec.quality,
          enrolled: await vbin.exists(),
        ));
      } catch (_) {}
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  /// Xoa 1 ban thu (ca WAV + meta).
  Future<void> deleteRecording(String slug) async {
    final dir = await recordingsDir;
    final recDir = Directory('${dir.path}/$slug');
    if (await recDir.exists()) await recDir.delete(recursive: true);
  }

  /// Nhap file .vbin da enroll tren PC vao app (qua file picker).
  /// [sourcePath]: duong dan file .vbin duoc chon.
  /// Tra ve true neu copy thanh cong (giong dung duoc ngay sau do).
  Future<bool> importEnrolledVoice(String sourcePath) async {
    try {
      final src = File(sourcePath);
      if (!await src.exists()) return false;
      final name = sourcePath.split('/').last;
      final dir = await voicesDir;
      await src.copy('${dir.path}/$name');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Doc PCM 16-bit mono tu file WAV (bo qua header; ho tro fmt/data chunk).
  static Int16List _readPcm16(Uint8List bytes) {
    // Tim chunk 'data'.
    var dataOff = -1;
    var dataLen = 0;
    var i = 12;
    while (i + 8 <= bytes.length) {
      final id = String.fromCharCodes(bytes.sublist(i, i + 4));
      final size = ByteData.sublistView(bytes, i + 4, i + 8)
          .getUint32(0, Endian.little);
      if (id == 'data') {
        dataOff = i + 8;
        dataLen = size;
        break;
      }
      i += 8 + size + (size % 2);
    }
    if (dataOff < 0) return Int16List(0);
    final n = math.min(dataLen ~/ 2, (bytes.length - dataOff) ~/ 2);
    final bd = ByteData.sublistView(bytes, dataOff, dataOff + n * 2);
    final out = Int16List(n);
    for (var k = 0; k < n; k++) {
      out[k] = bd.getInt16(k * 2, Endian.little);
    }
    return out;
  }

  static int _readSampleRate(Uint8List bytes) {
    // fmt chunk nam ngay sau RIFF header (offset 24: sample rate).
    if (bytes.length < 28) return 44100;
    return ByteData.sublistView(bytes, 24, 28)
        .getUint32(0, Endian.little);
  }

  static String _slugify(String name) {
    var s = name.toLowerCase();
    const accents = {
      'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ả': 'a', 'ạ': 'a',
      'ă': 'a', 'ắ': 'a', 'ằ': 'a', 'ẳ': 'a', 'ẵ': 'a', 'ặ': 'a',
      'è': 'e', 'é': 'e', 'ê': 'e', 'ẻ': 'e', 'ẹ': 'e',
      'ề': 'e', 'ế': 'e', 'ể': 'e', 'ễ': 'e', 'ệ': 'e',
      'ì': 'i', 'í': 'i', 'î': 'i', 'ĩ': 'i', 'ỉ': 'i', 'ị': 'i',
      'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ỏ': 'o', 'ọ': 'o',
      'ồ': 'o', 'ố': 'o', 'ổ': 'o', 'ỗ': 'o', 'ộ': 'o',
      'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ở': 'o', 'ỡ': 'o', 'ợ': 'o',
      'ù': 'u', 'ú': 'u', 'û': 'u', 'ũ': 'u', 'ủ': 'u', 'ụ': 'u',
      'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ử': 'u', 'ữ': 'u', 'ự': 'u',
      'ỳ': 'y', 'ý': 'y', 'ŷ': 'y', 'ỹ': 'y', 'ỷ': 'y', 'ỵ': 'y',
    };
    for (final e in accents.entries) {
      s = s.replaceAll(e.key, e.value);
    }
    s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    s = s.replaceAll(RegExp(r'-+'), '-').trim();
    s = s.replaceAll(RegExp(r'^-|-$'), '');
    return s.isEmpty ? 'voice' : s;
  }
}

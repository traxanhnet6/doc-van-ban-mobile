import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

/// Vector giong VieNeu cho 1 giong: x-vector [192] + style tokens [50, 256].
class VieNeuVoiceData {
  final Float32List speakerEmb; // 192
  final Float32List style; // 50*256 = 12800
  const VieNeuVoiceData(this.speakerEmb, this.style);
}

/// Nap vector giong VieNeu (speaker_emb + style) cho engine suy luan.
///
/// Thu tu uu tien:
/// 1. File binary `.vbin` trong thu muc giong tren may (tai ve theo yeu cau):
///    [speaker_emb 192 float32][style 50*256 float32] (FP32) hoac FP16
///    (xem manifest `voices-manifest.json`).
/// 2. File JSON preset goc (chi dung khi test tren PC / chua co binary).
///
/// Giong duoc cache trong bo nho sau khi nap. Giong chua tai se tra ve null
/// (caller tu quyet dinh: tai xuong, hoac fallback sang TTS he thong).
class VieNeuVoiceStore {
  static const int speakerDim = 192;
  static const int styleRows = 50;
  static const int styleCols = 256;

  final Map<String, VieNeuVoiceData> _cache = {};
  // Manifest dung chung cho moi instance (static) — de sau khi tai xong
  // goi giong day du, invalidateManifestCache() lam moi cho moi noi dung.
  static Map<String, dynamic>? _manifest;

  /// Xoa cache manifest (goi sau khi tai xong goi giong day du) — lan
  /// doc manifest ke tiep se doc lai file tren dia (ban day du 2.011 giong).
  static void invalidateManifestCache() {
    _manifest = null;
  }

  /// Thu muc chua file .vbin + manifest (trong app documents).
  Future<Directory> get _voicesDir async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/voices');
  }

  /// Slug hoa ten giong thanh ten file (khop voi tools/convert-voices.py).
  /// Slug hoa ten giong — giong logic slugify() trong tools/convert-voices.py
  /// (bo dau tieng Viet, bo phan [ID], chi giu a-z0-9 + '-').
  /// Vd: "Minh Quân" -> "minh-quan".
  static String slug(String name) {
    var s = name.toLowerCase();
    s = s.replaceAll(RegExp(r'\[[^\]]*\]'), '');
    // Bo dau tieng Viet — KHOP slugify() Python (NFKD + bo combining):
    // 'đ' KHONG phan tach duoc nen bi regex [^a-z0-9] loai bo (vd "Đức Trí"
    // -> "uc-tri", dung ten file that trong manifest). Khong map 'đ'->'d'.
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

  /// Doc manifest (neu co) — tra ve map ten giong -> entry {file, size, sha256}.
  Future<Map<String, dynamic>> manifest() async {
    if (_manifest != null) return _manifest!;
    try {
      final dir = await _voicesDir;
      final f = File('${dir.path}/voices-manifest.json');
      if (await f.exists()) {
        _manifest =
            jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        return _manifest!;
      }
    } catch (_) {}
    // Fallback: manifest ship kem trong asset (neu co).
    try {
      final raw =
          await rootBundle.loadString('assets/voices-manifest.json');
      _manifest = jsonDecode(raw) as Map<String, dynamic>;
      return _manifest!;
    } catch (_) {}
    return {};
  }

  /// Ten file .vbin chinh xac cua giong — uu tien manifest, fallback slug.
  /// Manifest la nguon dung nhat vi slug Dart khong tai tao duoc suffix [ID]
  /// (vd "Ngọc Huyền - Warm & Expressive [SlIbvAdjmZF2ISXRI3SJ]" ->
  /// file "ngoc-huyen-warm-expressive-slibvadj.vbin").
  Future<String> fileName(String name) async {
    try {
      final m = await manifest();
      final voices = m['voices'];
      if (voices is List) {
        for (final e in voices) {
          if (e is Map && e['name'] == name && e['file'] is String) {
            return e['file'] as String;
          }
        }
      }
    } catch (_) {}
    return '${slug(name)}.vbin';
  }

  /// Kiem tra giong da tai ve (co file .vbin) chua.
  Future<bool> isDownloaded(String name) async {
    if (_cache.containsKey(name)) return true;
    final dir = await _voicesDir;
    final file = File('${dir.path}/${await fileName(name)}');
    return file.exists();
  }

  /// Nap vector 1 giong. Tra ve null neu chua tai / khong tim thay.
  Future<VieNeuVoiceData?> load(String name) async {
    if (_cache.containsKey(name)) return _cache[name];
    // 1. File binary tren may.
    try {
      final dir = await _voicesDir;
      final file = File('${dir.path}/${await fileName(name)}');
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        final data = _decodeVbin(bytes);
        if (data != null) {
          _cache[name] = data;
          return data;
        }
      }
    } catch (_) {}
    // 2. Fallback: asset .vbin ship kem (neu co — chi vai giong mac dinh).
    try {
      final bytes =
          await rootBundle.load('assets/voices/${await fileName(name)}');
      final data = _decodeVbin(bytes.buffer.asUint8List());
      if (data != null) {
        _cache[name] = data;
        return data;
      }
    } catch (_) {}
    return null;
  }

  /// Giai ma file .vbin (format vbin-1, xem tools/convert-voices.py):
  /// header 32 byte: magic "VBIN", version u16, dtype_code u16
  /// (0=fp16, 1=fp32), emb_len u32, rows u32, cols u32, 12 byte du tru;
  /// sau do: speaker_emb (emb_len so) + style (rows*cols so) theo dtype.
  VieNeuVoiceData? _decodeVbin(Uint8List bytes) {
    if (bytes.length < 32) return null;
    if (bytes[0] != 0x56 || // 'V'
        bytes[1] != 0x42 || // 'B'
        bytes[2] != 0x49 || // 'I'
        bytes[3] != 0x4E) {
      return null; // khong phai .vbin
    }
    final bd = bytes.buffer.asByteData(bytes.offsetInBytes);
    final dtypeCode = bd.getUint16(6, Endian.little);
    final embLen = bd.getUint32(8, Endian.little);
    final rows = bd.getUint32(12, Endian.little);
    final cols = bd.getUint32(16, Endian.little);
    if (embLen != speakerDim || rows != styleRows || cols != styleCols) {
      return null; // shape khong dung
    }
    final n = embLen + rows * cols;
    final data = bytes.sublist(32);
    Float32List f;
    if (dtypeCode == 0) {
      // fp16
      if (data.length < n * 2) return null;
      final half = data.buffer.asUint16List(
          data.offsetInBytes, n);
      f = Float32List(n);
      for (var i = 0; i < n; i++) {
        f[i] = _halfToFloat(half[i]);
      }
    } else if (dtypeCode == 1) {
      // fp32
      if (data.length < n * 4) return null;
      f = Float32List.fromList(
          data.buffer.asFloat32List(data.offsetInBytes, n));
    } else {
      return null; // dtype khong biet
    }
    return VieNeuVoiceData(
      Float32List.fromList(f.sublist(0, embLen)),
      Float32List.fromList(f.sublist(embLen)),
    );
  }

  /// Chuyen float16 (uint16 bits) -> float32.
  static double _halfToFloat(int h) {
    final sign = (h >> 15) & 1;
    final exp = (h >> 10) & 0x1f;
    final mant = h & 0x3ff;
    double v;
    if (exp == 0) {
      v = mant / 1024.0 * 0.00006103515625; // 2^-14
    } else if (exp == 31) {
      v = mant == 0 ? double.infinity : double.nan;
    } else {
      v = (1 + mant / 1024.0) * _pow2(exp - 15);
    }
    return sign == 1 ? -v : v;
  }

  static double _pow2(int e) {
    var r = 1.0;
    if (e >= 0) {
      for (var i = 0; i < e; i++) {
        r *= 2;
      }
    } else {
      for (var i = 0; i < -e; i++) {
        r /= 2;
      }
    }
    return r;
  }

  /// Luu file .vbin da tai ve vao thu muc giong (goi sau khi download xong).
  Future<void> saveDownloaded(String name, Uint8List bytes) async {
    final dir = await _voicesDir;
    await dir.create(recursive: true);
    await File('${dir.path}/${await fileName(name)}').writeAsBytes(bytes);
    _cache.remove(name);
  }

  /// Nap truc tiep tu JSON preset (chi dung khi test / chua co binary).
  /// [presetsJson] la noi dung file voices-voice1-nano.json (map presets).
  static VieNeuVoiceData? fromPresetJson(
      Map<String, dynamic> presets, String name) {
    final p = presets[name] as Map<String, dynamic>?;
    if (p == null) return null;
    final spkRaw = p['speaker_emb'] as List?;
    final styleRaw = p['style'] as List?;
    if (spkRaw == null || styleRaw == null) return null;
    final spk = Float32List(192);
    for (var i = 0; i < 192 && i < spkRaw.length; i++) {
      spk[i] = (spkRaw[i] as num).toDouble();
    }
    final style = Float32List(50 * 256);
    var k = 0;
    for (final row in styleRaw) {
      for (final v in (row as List)) {
        if (k >= style.length) break;
        style[k++] = (v as num).toDouble();
      }
    }
    return VieNeuVoiceData(spk, style);
  }
}

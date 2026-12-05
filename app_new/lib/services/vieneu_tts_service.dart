import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';

import '../models/intonation.dart';
import 'vieneu_engine.dart';
import 'vieneu_voice_store.dart';
import 'wav_writer.dart';

/// Doc van ban bang giong VieNeu TRUC TIEP tren may (ONNX Runtime Mobile).
///
/// Pipeline: text tieng Viet → [phonemize] (G2P Dart) → [VieNeuEngine]
/// (text_encoder → duration → Euler → decoder) → waveform 24 kHz → phat
/// qua audioplayers / ghi file WAV.
///
/// [phonemize] duoc truyen vao tu ngoai (ham `phonemizeText` trong
/// `vietnamese_g2p.dart`) de service nay khong phu thuoc truc tiep vao
/// file G2P — de test va de doi G2P sau nay.
///
/// Luu y:
/// - Model (~139 MB) KHONG nhung vao APK: tai 1 lan sau khi cai, luu vao
///   thu muc documents/models/vieneu-nano. Neu chua tai, [isModelReady]
///   tra false — caller hien man hinh tai model truoc khi doc.
/// - Giong: [VieNeuVoiceStore] — 10 giong ship san, con lai tai theo yeu cau.
/// - Toc do doc: `tone.rate` (0.5–1.5) → `speed` cua engine.
///   `tone.pitch`/`tone.volume`: ap dung hau xu ly (pitch-shift don gian
///   chua ho tro — hien chi ap volume).
class VieNeuTtsService {
  /// Ham chuyen text → phoneme IPA (vd `phonemizeText` tu vietnamese_g2p.dart).
  final String Function(String text) phonemize;

  /// Duong dan thu muc model — chi dung cho test (mac dinh: null =
  /// documents/models/vieneu-nano). Cho phep test e2e tro thang toi
  /// bundle model trong repo ma khong can copy 139 MB vao documents.
  final String? modelDirOverride;

  final VieNeuEngine _engine = VieNeuEngine();
  final VieNeuVoiceStore _voices = VieNeuVoiceStore();
  // AudioPlayer chi tao khi can phat (speak) — khong tao o constructor,
  // de service dung duoc trong test VM (khong co plugin am thanh)
  // va de synthesize/synthesizeToFile chay khong can audio.
  AudioPlayer? _player;

  bool _ready = false;
  bool _stopped = false;

  VieNeuTtsService({required this.phonemize, this.modelDirOverride});

  /// Thu muc model tren may (documents/models/vieneu-nano).
  Future<Directory> get modelDir async {
    if (modelDirOverride != null) return Directory(modelDirOverride!);
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/models/vieneu-nano');
  }

  /// Model da tai day du (4 file .onnx + config) chua?
  Future<bool> get isModelReady async {
    final dir = await modelDir;
    for (final name in [
      'text_encoder.fp16.onnx',
      'duration_predictor.int8.onnx',
      'vector_estimator.fp16.onnx',
      'codec_decoder.fp16.onnx',
    ]) {
      if (!await File('${dir.path}/$name').exists()) return false;
    }
    return true;
  }

  /// Nap model (goi 1 lan khi mo app / truoc khi doc).
  /// Tra false neu model chua tai — caller can tai truoc.
  Future<bool> init() async {
    if (_ready && _engine.isLoaded) return true;
    final dir = await modelDir;
    if (!await isModelReady) return false;
    await _engine.load(modelDir: dir.path);
    _ready = _engine.isLoaded;
    return _ready;
  }

  /// Doc 1 doan bang giong [voiceName] + ngu dieu [tone]. Tra ve khi doc xong.
  Future<void> speak(
      String text, String voiceName, Intonation tone) async {
    if (!await init()) {
      throw StateError('Model VieNeu chua tai — can tai model truoc.');
    }
    final voice = await _voices.load(voiceName);
    if (voice == null) {
      throw StateError('Giong "$voiceName" chua tai — can tai giong truoc.');
    }
    _stopped = false;
    final wav = await synthesize(text, voice, tone);
    if (_stopped || wav.isEmpty) return;
    // Ghi file tam roi phat (audioplayers phat file de hon phat bytes).
    final tmp = await _tempWav();
    await WavWriter.writeFloat32(tmp.path, wav);
    final player = _player ??= AudioPlayer();
    await player.play(DeviceFileSource(tmp.path));
    await player.onPlayerComplete.first;
  }

  /// Tong hop 1 doan thanh waveform (khong phat). Dung chung cho
  /// speak() va synthesizeToFile().
  Future<Float32List> synthesize(
      String text, VieNeuVoiceData voice, Intonation tone) async {
    if (!await init()) {
      throw StateError('Model VieNeu chua tai.');
    }
    final chunks = _splitSentences(text);
    final out = <double>[];
    for (final chunk in chunks) {
      if (_stopped) break;
      final phones = phonemize(chunk);
      if (phones.trim().isEmpty) continue;
      final wav = await _engine.synthesizeChunk(
        phones,
        voice.speakerEmb,
        voice.style,
        speed: tone.rate,
      );
      out.addAll(wav.map((e) => e * tone.volume));
      // Nghi giua cac cau: 0,5s (giong hang V3_GAP_SILENCE sentence).
      out.addAll(List<double>.filled(12000, 0.0));
    }
    return Float32List.fromList(out);
  }

  /// Xuat 1 doan thanh file WAV. Tra ve duong dan file.
  Future<String> synthesizeToFile(
      String text, String voiceName, Intonation tone, String outPath) async {
    if (!await init()) {
      throw StateError('Model VieNeu chua tai.');
    }
    final voice = await _voices.load(voiceName);
    if (voice == null) {
      throw StateError('Giong "$voiceName" chua tai.');
    }
    _stopped = false;
    final wav = await synthesize(text, voice, tone);
    final file = File(outPath);
    await WavWriter.writeFloat32(file.path, wav);
    return file.path;
  }

  Future<void> stop() async {
    _stopped = true;
    await _player?.stop();
  }

  Future<void> dispose() async {
    await _player?.dispose();
    await _engine.dispose();
  }

  /// Tach text thanh cau (moi cau ≤ ~15s doc — gioi han cua model).
  List<String> _splitSentences(String text) {
    final parts = text
        .split(RegExp(r'(?<=[.!?…])\s+|\n+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return parts.isEmpty ? [text] : parts;
  }

  Future<File> _tempWav() async {
    final tmp = await getTemporaryDirectory();
    return File(
        '${tmp.path}/vieneu-play-${DateTime.now().millisecondsSinceEpoch}.wav');
  }
}

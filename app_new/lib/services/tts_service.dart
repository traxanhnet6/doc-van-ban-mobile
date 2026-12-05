import 'dart:io';
import 'package:flutter_tts/flutter_tts.dart';
import '../models/intonation.dart';

/// Doc van ban bang TTS HE THONG cua may (Android TextToSpeech / iOS AVSpeech).
/// - Chay OFFLINE neu may da cai giong offline (Android: cai them trong
///   Cai dat > Ngon ngu > Text-to-speech; iOS: giong he thong co san).
/// - Giong doc la giong HE THONG, KHONG phai giong VieNeu.
///   Giong VieNeu (2.011 giong) duoc render tren PC bang VieNeu Nano —
///   app xuat render-job JSON de PC render, va phat lai file MP3 da render.
/// - Xuat file: Android ho tro synthesizeToFile (WAV); iOS han che hon.
class TtsService {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  String? _currentLanguage;

  Future<void> init({String language = 'vi-VN'}) async {
    if (_ready && _currentLanguage == language) return;
    await _tts.setLanguage(language);
    await _tts.setSpeechRate(1.0);
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);
    _ready = true;
    _currentLanguage = language;
  }

  Future<List<String>> availableLanguages() async {
    try {
      final langs = await _tts.getLanguages;
      return langs.map((e) => e.toString()).toList();
    } catch (_) {
      return ['vi-VN'];
    }
  }

  /// Doc 1 doan voi ngu dieu da chon. Tra ve khi doc xong doan.
  Future<void> speak(String text, Intonation tone) async {
    await init();
    await _tts.setSpeechRate(tone.rate);
    await _tts.setPitch(tone.pitch);
    await _tts.setVolume(tone.volume);
    await _tts.speak(text);
  }

  Future<void> stop() async => _tts.stop();
  Future<void> pause() async => _tts.pause();

  /// Xuat 1 doan thanh file am thanh (Android: WAV; iOS: co the khong ho tro).
  /// Tra ve duong dan file, hoac null neu nen tang khong ho tro.
  Future<String?> synthesizeToFile(
      String text, Intonation tone, String outPath) async {
    if (!Platform.isAndroid) return null; // iOS: flutter_tts chua ho tro xuat file
    await init();
    await _tts.setSpeechRate(tone.rate);
    await _tts.setPitch(tone.pitch);
    await _tts.setVolume(tone.volume);
    final fileName = outPath.split('/').last;
    final dir = outPath.substring(0, outPath.length - fileName.length);
    final ok = await _tts.synthesizeToFile(text, fileName);
    if (ok == 1) return dir + fileName;
    return null;
  }
}

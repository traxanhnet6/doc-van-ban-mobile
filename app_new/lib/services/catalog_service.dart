import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/intonation.dart';
import '../models/voice.dart';

/// Nap danh muc giong (2.011 giong, file JSON gon ~425KB) + 12 preset ngu dieu.
/// Chi nap 1 lan, cache trong bo nho.
class CatalogService {
  static List<Voice>? _voices;
  static List<Intonation>? _tones;

  static Future<List<Voice>> voices() async {
    if (_voices != null) return _voices!;
    final raw = await rootBundle.loadString('assets/voices-catalog.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final list = (data['voices'] as List)
        .map((e) => Voice.fromJson(e as Map<String, dynamic>))
        .toList();
    _voices = list;
    return list;
  }

  static Future<List<Intonation>> tones() async {
    if (_tones != null) return _tones!;
    final raw = await rootBundle.loadString('assets/intonations.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final list = (data['presets'] as List)
        .map((e) => Intonation.fromJson(e as Map<String, dynamic>))
        .toList();
    _tones = list;
    return list;
  }

  static Future<Intonation> defaultTone() async {
    final tones = await CatalogService.tones();
    return tones.firstWhere((t) => t.id == 'hoi-thoai', orElse: () => tones.first);
  }

  /// Tim giong theo ten (khop chinh xac hoac chua chuoi).
  static Future<List<Voice>> searchVoices(String query, {int limit = 50}) async {
    final all = await voices();
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return all.take(limit).toList();
    final hits = all.where((v) =>
        v.name.toLowerCase().contains(q) ||
        v.desc.toLowerCase().contains(q));
    return hits.take(limit).toList();
  }
}

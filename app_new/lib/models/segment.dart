import 'intonation.dart';

/// Mot doan doc: 1 cau/doan van ban, gan voi 1 vai (nhan vat) + 1 ngu dieu.
/// Dung chung cho ca van ban thuong va phu de (phu de co them start/end).
class Segment {
  final String text;
  final String role; // ten vai / nhan vat (vd 'Nguoi dan 1', 'Nhan vat A')
  final String voiceName; // ten giong VieNeu da chon cho vai nay
  final Intonation intonation;
  final Duration? start; // chi co voi phu de
  final Duration? end; // chi co voi phu de
  final int index;

  const Segment({
    required this.text,
    required this.role,
    required this.voiceName,
    required this.intonation,
    this.start,
    this.end,
    required this.index,
  });

  bool get isSubtitle => start != null && end != null;

  Map<String, dynamic> toJson() => {
        'index': index,
        'text': text,
        'role': role,
        'voice': voiceName,
        'intonation': intonation.id,
        if (start != null) 'start_ms': start!.inMilliseconds,
        if (end != null) 'end_ms': end!.inMilliseconds,
      };
}

/// Mot vai (nhan vat) trong tai lieu/podcast: ten vai + giong da gan.
class Role {
  final String name;
  String voiceName;
  Role({required this.name, this.voiceName = ''});
}

/// Du an doc: tap hop cac doan + vai, kem ten file goc.
class ReadingProject {
  final String title;
  final String sourceKind; // 'text' | 'subtitle' | 'paste'
  final String sourceName;
  final List<Role> roles;
  final List<Segment> segments;
  final DateTime createdAt;

  ReadingProject({
    required this.title,
    required this.sourceKind,
    required this.sourceName,
    required this.roles,
    required this.segments,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Xuat render-job JSON de PC (VieNeu Nano) render thanh MP3 giong VieNeu.
  Map<String, dynamic> toRenderJob() => {
        'app': 'doc-van-ban',
        'version': 1,
        'title': title,
        'source': sourceName,
        'source_kind': sourceKind,
        'roles': [
          for (final r in roles) {'name': r.name, 'voice': r.voiceName}
        ],
        'segments': [for (final s in segments) s.toJson()],
      };
}

/// Preset ngu dieu cho tung doan doc.
/// Anh huong toi toc do (rate), cao do (pitch), am luong khi doc bang TTS he thong.
/// Khi render bang VieNeu tren PC, preset nay duoc ghi vao render-job de PC ap dung.
class Intonation {
  final String id;
  final String name;
  final String desc;
  final double rate; // 0.5 - 1.5
  final double pitch; // 0.5 - 1.5
  final double volume; // 0.0 - 1.0

  const Intonation({
    required this.id,
    required this.name,
    required this.desc,
    required this.rate,
    required this.pitch,
    required this.volume,
  });

  factory Intonation.fromJson(Map<String, dynamic> j) => Intonation(
        id: j['id'] as String? ?? 'khac',
        name: j['name'] as String? ?? '',
        desc: j['desc'] as String? ?? '',
        rate: (j['rate'] as num? ?? 1.0).toDouble(),
        pitch: (j['pitch'] as num? ?? 1.0).toDouble(),
        volume: (j['volume'] as num? ?? 1.0).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'rate': rate,
        'pitch': pitch,
        'volume': volume,
      };
}

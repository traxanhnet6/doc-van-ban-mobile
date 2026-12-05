/// Mot giong trong danh muc 2.011 giong VieNeu.
/// Chi chua metadata (ten, gioi tinh, mo ta, nhom ngu dieu) — KHONG chua
/// speaker_emb/style (nang 233MB). Audio giong VieNeu duoc render tren PC.
class Voice {
  final String name;
  final String gender; // 'male' | 'female'
  final String desc;
  final String intonationGroup; // vd 'tram-sau', 'hoi-thoai'... (trich tu desc)

  const Voice({
    required this.name,
    required this.gender,
    required this.desc,
    required this.intonationGroup,
  });

  factory Voice.fromJson(Map<String, dynamic> j) {
    final desc = (j['desc'] as String? ?? '');
    // desc co dang '... (voice1.pro, nhom tram-sau)' — trich nhom
    var group = 'khac';
    final m = RegExp(r'nhom\s+([a-z\-]+)').firstMatch(desc);
    if (m != null) group = m.group(1)!;
    return Voice(
      name: j['name'] as String? ?? '',
      gender: j['gender'] as String? ?? '',
      desc: desc,
      intonationGroup: group,
    );
  }

  bool get isMale => gender == 'male';
  String get genderLabel => isMale ? 'Nam' : 'Nữ';

  /// Ten hien thi gon (bo phan [ID] cuoi ten neu co).
  String get shortName {
    final i = name.indexOf(' [');
    return i > 0 ? name.substring(0, i) : name;
  }
}

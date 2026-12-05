/// Doc file phu de SRT / VTT / ASS thanh danh sach cue (start, end, text).
/// Khong phu thuoc thu vien ngoai — parse thu cong, chay offline.

class SubtitleCue {
  final Duration start;
  final Duration end;
  final String text;
  const SubtitleCue({required this.start, required this.end, required this.text});
}

class SubtitleParser {
  /// Tu dong nhan dinh dang theo duoi file hoac noi dung.
  static List<SubtitleCue> parse(String content, String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.ass') || lower.endsWith('.ssa')) {
      return _parseAss(content);
    }
    if (lower.endsWith('.vtt') || content.trimLeft().startsWith('WEBVTT')) {
      return _parseVtt(content);
    }
    return _parseSrt(content);
  }

  // ---------- SRT ----------
  static List<SubtitleCue> _parseSrt(String content) {
    final cues = <SubtitleCue>[];
    // Khoi: so thu tu / thoi gian / text (1+ dong), cach nhau dong trong.
    final blocks = content.replaceAll('\r\n', '\n').split(RegExp(r'\n\s*\n'));
    final timeRe = RegExp(
        r'(\d+):(\d+):(\d+)[,.](\d+)\s*-->\s*(\d+):(\d+):(\d+)[,.](\d+)');
    for (final block in blocks) {
      final lines =
          block.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      if (lines.isEmpty) continue;
      // Bo dong so thu tu neu co (chi gom so).
      var i = 0;
      if (lines.length > 1 && RegExp(r'^\d+$').hasMatch(lines[0])) i = 1;
      if (i >= lines.length) continue;
      final m = timeRe.firstMatch(lines[i]);
      if (m == null) continue;
      final start = Duration(
        hours: int.parse(m.group(1)!),
        minutes: int.parse(m.group(2)!),
        seconds: int.parse(m.group(3)!),
        milliseconds: int.parse(m.group(4)!),
      );
      final end = Duration(
        hours: int.parse(m.group(5)!),
        minutes: int.parse(m.group(6)!),
        seconds: int.parse(m.group(7)!),
        milliseconds: int.parse(m.group(8)!),
      );
      final text = lines
          .sublist(i + 1)
          .join(' ')
          .replaceAll(RegExp(r'<[^>]*>'), '') // bo tag HTML
          .replaceAll(RegExp(r'\{[^}]*\}'), '') // bo tag {..}
          .trim();
      if (text.isEmpty) continue;
      cues.add(SubtitleCue(start: start, end: end, text: text));
    }
    cues.sort((a, b) => a.start.compareTo(b.start));
    return cues;
  }

  // ---------- VTT ----------
  static List<SubtitleCue> _parseVtt(String content) {
    // VTT giong SRT, chi khac header WEBVTT + timestamp dung dau '.'
    // Bo header WEBVTT va cac dong NOTE/Style/Region.
    final lines = content.replaceAll('\r\n', '\n').split('\n');
    final kept = <String>[];
    var skip = false;
    for (final line in lines) {
      final t = line.trim();
      if (t.startsWith('WEBVTT') || t.startsWith('NOTE')) {
        skip = t.startsWith('NOTE');
        continue;
      }
      if (skip) {
        if (t.isEmpty) skip = false;
        continue;
      }
      if (t.startsWith('STYLE') || t.startsWith('REGION')) {
        skip = true;
        continue;
      }
      kept.add(line);
    }
    return _parseSrt(kept.join('\n'));
  }

  // ---------- ASS / SSA ----------
  static List<SubtitleCue> _parseAss(String content) {
    final cues = <SubtitleCue>[];
    var inEvents = false;
    List<String> format = [];
    for (final raw in content.replaceAll('\r\n', '\n').split('\n')) {
      final line = raw.trim();
      if (line.startsWith('[Events]')) {
        inEvents = true;
        continue;
      }
      if (line.startsWith('[')) {
        inEvents = false;
        continue;
      }
      if (!inEvents) continue;
      if (line.startsWith('Format:')) {
        format = line
            .substring('Format:'.length)
            .split(',')
            .map((e) => e.trim().toLowerCase())
            .toList();
        continue;
      }
      if (line.startsWith('Dialogue:')) {
        final body = line.substring('Dialogue:'.length);
        // Format co the co dau phay trong Text — chi tach theo so truong format.
        final parts = _splitAssFields(body, format.length);
        if (parts.length < format.length) continue;
        final idx = (String name) => format.indexOf(name);
        final startS = parts[idx('start')];
        final endS = parts[idx('end')];
        var text = parts[idx('text')];
        // Bo override tag {\...} va \N
        text = text
            .replaceAll(RegExp(r'\{[^}]*\}'), '')
            .replaceAll(r'\N', ' ')
            .replaceAll(r'\n', ' ')
            .trim();
        final start = _parseAssTime(startS);
        final end = _parseAssTime(endS);
        if (start == null || end == null || text.isEmpty) continue;
        cues.add(SubtitleCue(start: start, end: end, text: text));
      }
    }
    cues.sort((a, b) => a.start.compareTo(b.start));
    return cues;
  }

  static List<String> _splitAssFields(String body, int count) {
    final parts = <String>[];
    var cur = StringBuffer();
    var commas = 0;
    for (var i = 0; i < body.length; i++) {
      final c = body[i];
      if (c == ',' && commas < count - 1) {
        parts.add(cur.toString());
        cur = StringBuffer();
        commas++;
      } else {
        cur.write(c);
      }
    }
    parts.add(cur.toString());
    return parts;
  }

  static Duration? _parseAssTime(String s) {
    // H:MM:SS.cc
    final m = RegExp(r'(\d+):(\d+):(\d+)\.(\d+)').firstMatch(s.trim());
    if (m == null) return null;
    return Duration(
      hours: int.parse(m.group(1)!),
      minutes: int.parse(m.group(2)!),
      seconds: int.parse(m.group(3)!),
      milliseconds: int.parse(m.group(4)!) * 10,
    );
  }
}

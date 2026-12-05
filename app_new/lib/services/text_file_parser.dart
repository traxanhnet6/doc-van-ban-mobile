import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Trich van ban tu file thuong: TXT / DOCX / PDF.
/// Chay offline hoan toan. PDF chi trich duoc text layer (khong OCR).

class TextFileParser {
  /// Tra ve van ban, hoac throw neu khong doc duoc.
  static Future<String> extract(String fileName, Uint8List bytes) async {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.txt') || lower.endsWith('.md') || lower.endsWith('.srt')) {
      return utf8.decode(bytes, allowMalformed: true);
    }
    if (lower.endsWith('.docx')) return _docx(bytes);
    if (lower.endsWith('.pdf')) return _pdf(bytes);
    // Mac dinh: thu doc nhu text.
    return utf8.decode(bytes, allowMalformed: true);
  }

  // DOCX = zip chua word/document.xml
  static String _docx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final entry = archive.findFile('word/document.xml');
    if (entry == null) throw Exception('Khong tim thay word/document.xml');
    final xmlStr = utf8.decode(entry.content as List<int>);
    final doc = XmlDocument.parse(xmlStr);
    final buf = StringBuffer();
    for (final p in doc.findAllElements('w:p')) {
      final line = p
          .findAllElements('w:t')
          .map((e) => e.innerText)
          .join('');
      if (line.trim().isNotEmpty) buf.writeln(line);
    }
    final out = buf.toString().trim();
    if (out.isEmpty) throw Exception('DOCX khong co text');
    return out;
  }

  // PDF: trich cac chuoi text trong content stream (don gian, khong day du
  // nhu trinh doc PDF chuyen dung; du cho PDF co text layer).
  static String _pdf(Uint8List bytes) {
    final raw = latin1.decode(bytes, allowInvalid: true);
    final buf = StringBuffer();
    // Chuoi trong ngoac ( ...) va <...> hex trong stream.
    final strRe = RegExp(r'\((?:[^()\\]|\\.)*\)');
    for (final m in strRe.allMatches(raw)) {
      var s = m.group(0)!;
      s = s.substring(1, s.length - 1);
      s = s
          .replaceAll(r'\(', '(')
          .replaceAll(r'\)', ')')
          .replaceAll(r'\\', r'\')
          .replaceAll(r'\n', ' ');
      // Loc: chi giu chuoi co ky tu doc duoc, dai >= 2.
      final clean = s.replaceAll(RegExp(r'[^\x20-\x7EÀ-ỹ]'), '').trim();
      if (clean.length >= 2) buf.write(clean + ' ');
    }
    final out = buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (out.length < 10) {
      throw Exception(
          'Khong trich duoc text tu PDF (co the la PDF scan/anh — can OCR, chua ho tro).');
    }
    return out;
  }

  /// Cat van ban dai thanh cac doan doc (moi doan ~1-3 cau, <= ~500 ky tu)
  /// de TTS doc tung doan va hien thi tien do.
  static List<String> splitSegments(String text, {int maxChars = 500}) {
    final out = <String>[];
    // Cat theo doan van truoc.
    final paras = text
        .replaceAll('\r\n', '\n')
        .split(RegExp(r'\n\s*\n'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    for (final p in paras) {
      if (p.length <= maxChars) {
        out.add(p);
        continue;
      }
      // Cat theo cau.
      final sentences = p.split(RegExp(r'(?<=[.!?…])\s+'));
      var cur = StringBuffer();
      for (final s in sentences) {
        if (cur.length + s.length + 1 > maxChars && cur.isNotEmpty) {
          out.add(cur.toString().trim());
          cur = StringBuffer();
        }
        if (cur.isNotEmpty) cur.write(' ');
        cur.write(s);
      }
      if (cur.isNotEmpty) out.add(cur.toString().trim());
    }
    return out;
  }
}

import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../models/intonation.dart';
import '../models/segment.dart';
import '../services/catalog_service.dart';
import '../services/subtitle_parser.dart';
import '../services/text_file_parser.dart';
import 'reader_screen.dart';

/// Trang chu: nhap/dan van ban, hoac mo file (TXT/DOCX/PDF/SRT/VTT/ASS).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _textCtl = TextEditingController();
  bool _busy = false;
  String? _status;

  Future<void> _openReader(ReadingProject project) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ReaderScreen(project: project)),
    );
  }

  Future<Intonation> _defaultTone() => CatalogService.defaultTone();

  void _readPastedText() async {
    final text = _textCtl.text.trim();
    if (text.isEmpty) {
      setState(() => _status = 'Hay dan hoac go van ban truoc.');
      return;
    }
    final tone = await _defaultTone();
    final segments = TextFileParser.splitSegments(text);
    _openReader(ReadingProject(
      title: 'Van ban dan truc tiep',
      sourceKind: 'paste',
      sourceName: 'Dan truc tiep',
      roles: [Role(name: 'Nguoi dan')],
      segments: [
        for (var i = 0; i < segments.length; i++)
          Segment(
            text: segments[i],
            role: 'Nguoi dan',
            voiceName: '',
            intonation: tone,
            index: i,
          ),
      ],
    ));
  }

  Future<void> _pickFile() async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt', 'md', 'docx', 'pdf', 'srt', 'vtt', 'ass', 'ssa'],
        withData: true,
      );
      if (res == null || res.files.isEmpty) {
        setState(() => _busy = false);
        return;
      }
      final f = res.files.first;
      final bytes = f.bytes;
      if (bytes == null) throw Exception('Khong doc duoc file.');
      await _handleFile(f.name, bytes);
    } catch (e) {
      setState(() => _status = 'Loi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleFile(String name, Uint8List bytes) async {
    final tone = await _defaultTone();
    final lower = name.toLowerCase();
    final isSubtitle = lower.endsWith('.srt') ||
        lower.endsWith('.vtt') ||
        lower.endsWith('.ass') ||
        lower.endsWith('.ssa');
    if (isSubtitle) {
      final content = String.fromCharCodes(bytes);
      final cues = SubtitleParser.parse(content, name);
      if (cues.isEmpty) throw Exception('Khong doc duoc dong phu de nao.');
      await _openReader(ReadingProject(
        title: name,
        sourceKind: 'subtitle',
        sourceName: name,
        roles: [Role(name: 'Nguoi dan')],
        segments: [
          for (var i = 0; i < cues.length; i++)
            Segment(
              text: cues[i].text,
              role: 'Nguoi dan',
              voiceName: '',
              intonation: tone,
              start: cues[i].start,
              end: cues[i].end,
              index: i,
            ),
        ],
      ));
      return;
    }
    final text = await TextFileParser.extract(name, bytes);
    final segments = TextFileParser.splitSegments(text);
    if (segments.isEmpty) throw Exception('File khong co van ban.');
    await _openReader(ReadingProject(
      title: name,
      sourceKind: 'text',
      sourceName: name,
      roles: [Role(name: 'Nguoi dan')],
      segments: [
        for (var i = 0; i < segments.length; i++)
          Segment(
            text: segments[i],
            role: 'Nguoi dan',
            voiceName: '',
            intonation: tone,
            index: i,
          ),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Doc Van Ban — Offline')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Doc van ban, phu de thanh am thanh — offline, khong can mang.',
              style: TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 8),
            const Text(
              'Giong doc truc tiep tren may la giong HE THONG. '
              'De dung 2.011 giong VieNeu cua ban, hay xuat render-job '
              'o man hinh Doc roi render tren PC.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _textCtl,
              maxLines: 8,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Dan hoac go van ban vao day...',
                labelText: 'Van ban',
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _readPastedText,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Doc van ban nay'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickFile,
              icon: const Icon(Icons.folder_open),
              label: const Text('Mo file: TXT / DOCX / PDF / SRT / VTT / ASS'),
            ),
            if (_busy) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
            ],
            if (_status != null) ...[
              const SizedBox(height: 12),
              Text(_status!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 24),
            const _FeatureList(),
          ],
        ),
      ),
    );
  }
}

// Gioi thieu nhanh cac tinh nang (khong phai nut gia).
class _FeatureList extends StatelessWidget {
  const _FeatureList();
  @override
  Widget build(BuildContext context) {
    const items = [
      ('Tai lieu nhieu nhan vat', 'Gan giong rieng cho tung vai, doc theo ngu canh.'),
      ('Podcast', 'Hoi thoai nhieu nguoi dan, xuat MP3 nghe lien duoc.'),
      ('Phu de thanh am thanh', 'Doc SRT/VTT/ASS theo timestamp, chay an duoc.'),
      ('Chay an', 'Tao file am thanh van chay khi tat man hinh / dung app khac.'),
      ('Cap nhat phan mem', 'Kiem tra ban moi o muc Cai dat.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Tinh nang',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        for (final (t, d) in items)
          ListTile(
            leading: const Icon(Icons.check_circle_outline),
            title: Text(t),
            subtitle: Text(d),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
      ],
    );
  }
}

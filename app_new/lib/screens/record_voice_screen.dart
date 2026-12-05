import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/voice_recorder.dart';

/// Cac cau mau de doc khi thu am (moi cau ~15–20s doc — du 5s style +
/// toi da 30s x-vector cho enroll VieNeu). Chon cau co du thanh dieu,
/// phu am dau/cuoi da dang.
const List<String> kSampleTexts = [
  'Xin chào các bạn, tôi là người dẫn chương trình của buổi tối hôm nay. '
      'Chúng ta sẽ cùng nhau đi qua những câu chuyện thú vị về quê hương, '
      'về những con người bình dị mà phi thường, và về ước mơ vươn xa.',
  'Buổi sáng ở làng quê thật yên bình. Tiếng gà gáy vang từ xa, khói bếp '
      'bay lên từ những mái nhà tranh. Mẹ tôi đã dậy từ lúc gà gáy để nấu '
      'nồi cơm mới, còn cha tôi thì ra đồng từ khi trời còn chưa sáng hẳn.',
  'Câu chuyện bắt đầu vào một đêm mưa tầm tã. Anh lặng lẽ bước đi trên con '
      'đường làng vắng vẻ, trong lòng ngổn ngang bao suy nghĩ. Phía trước '
      'là ánh đèn le lói từ ngôi nhà nhỏ, nơi có người đang chờ đợi anh.',
];

/// Man hinh "Thu am giong": thu bang micro → nghe lai → dat ten → luu.
/// Ban thu duoc luu de enroll thanh giong VieNeu (hien tai enroll tren PC,
/// xem huong dan trong man hinh; sau khi co file .vbin thi nhap lai vao app).
class RecordVoiceScreen extends StatefulWidget {
  const RecordVoiceScreen({super.key});
  @override
  State<RecordVoiceScreen> createState() => _RecordVoiceScreenState();
}

class _RecordVoiceScreenState extends State<RecordVoiceScreen> {
  final _recorder = VoiceRecorder();
  final _player = AudioPlayer();
  final _nameCtl = TextEditingController();

  int _sampleIdx = 0;
  bool _isRecording = false;
  bool _isPlaying = false;
  Timer? _timer;
  int _recSeconds = 0;

  String? _wavPath; // file WAV vua thu xong (tam)
  RecordingQuality? _quality;
  List<VoiceRecording> _saved = [];
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSaved();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _isPlaying = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _player.dispose();
    _nameCtl.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final list = await _recorder.listRecordings();
    if (mounted) setState(() => _saved = list);
  }

  Future<void> _toggleRecord() async {
    if (_isRecording) {
      await _stopRecord();
      return;
    }
    // Xin quyen micro neu chua co.
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      setState(() => _error = 'Can quyen micro de thu am.');
      return;
    }
    setState(() {
      _error = null;
      _wavPath = null;
      _quality = null;
      _recSeconds = 0;
    });
    final ok = await _recorder.startRecording();
    if (!ok) {
      setState(() => _error = 'Khong bat dau thu am duoc (kiem tra quyen micro).');
      return;
    }
    setState(() => _isRecording = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _recSeconds++);
    });
  }

  Future<void> _stopRecord() async {
    _timer?.cancel();
    final path = await _recorder.stopRecording();
    setState(() => _isRecording = false);
    if (path == null || !await File(path).exists()) {
      setState(() => _error = 'Khong luu duoc ban thu.');
      return;
    }
    final q = await VoiceRecorder.analyze(path);
    setState(() {
      _wavPath = path;
      _quality = q;
    });
  }

  Future<void> _playBack() async {
    if (_wavPath == null) return;
    if (_isPlaying) {
      await _player.stop();
      setState(() => _isPlaying = false);
      return;
    }
    await _player.play(DeviceFileSource(_wavPath!));
    setState(() => _isPlaying = true);
  }

  Future<void> _save() async {
    final name = _nameCtl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Dat ten cho giong truoc khi luu.');
      return;
    }
    if (_wavPath == null || _quality == null) {
      setState(() => _error = 'Chua co ban thu de luu.');
      return;
    }
    setState(() => _saving = true);
    try {
      await _recorder.saveRecording(
        name: name,
        sampleText: kSampleTexts[_sampleIdx],
        wavPath: _wavPath!,
        quality: _quality!,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _wavPath = null;
        _quality = null;
        _nameCtl.clear();
        _recSeconds = 0;
      });
      await _loadSaved();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Da luu ban thu. Xem huong dan enroll ben duoi.')),
      );
    } catch (e) {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Nhap file .vbin da enroll tren PC vao app.
  Future<void> _importVbin() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['vbin'],
    );
    if (res == null || res.files.single.path == null) return;
    final ok =
        await _recorder.importEnrolledVoice(res.files.single.path!);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(ok
              ? 'Da nhap giong — dung duoc ngay trong man hinh Doc.'
              : 'Nhap that bai — kiem tra file .vbin.')),
    );
    await _loadSaved();
  }

  void _showEnrollHelp() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Enroll giong tren PC'),
        content: const SingleChildScrollView(
          child: Text(
            'App hien chua enroll truc tiep duoc (can them 4 model clone ~129 MB '
            'va buoc tinh fbank 80-mel — dang nghien cuu).\n\n'
            'Cach enroll hien tai (tren PC da cai VieNeu-TTS):\n'
            '1. Copy file reference.wav trong thu muc giong (xem duong dan o '
            'muc "Ban thu da luu" ben duoi) sang PC.\n'
            '2. Tren PC chay: python3 tools/enroll-recorded-voice.py '
            '<ten-giong> <file.wav>\n'
            '3. Script se tao file <ten-giong>.vbin.\n'
            '4. Copy file .vbin vao dien thoai, bam "Nhap giong (.vbin)" '
            'o tren de them vao danh sach giong.\n\n'
            'Sau do giong dung duoc ngay trong man hinh Doc (phan vai / podcast).',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Dong'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _quality;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thu am giong'),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: 'Enroll giong nhu the nao?',
            onPressed: _showEnrollHelp,
          ),
          IconButton(
            icon: const Icon(Icons.file_upload),
            tooltip: 'Nhap giong (.vbin)',
            onPressed: _importVbin,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Doc cau mau duoi day (doc cham, ro rang, o cho yen tinh). '
            'Can it nhat 5 giay; tot nhat 10–30 giay.',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 12),
          // Chon cau mau.
          DropdownButtonFormField<int>(
            value: _sampleIdx,
            decoration: const InputDecoration(
              labelText: 'Cau mau de doc',
              border: OutlineInputBorder(),
            ),
            items: List.generate(
              kSampleTexts.length,
              (i) => DropdownMenuItem(
                value: i,
                child: Text(
                  'Cau ${i + 1} (${kSampleTexts[i].length} ky tu)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            onChanged: _isRecording
                ? null
                : (v) => setState(() => _sampleIdx = v ?? 0),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                kSampleTexts[_sampleIdx],
                style: const TextStyle(fontSize: 16, height: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Nut thu am.
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _toggleRecord,
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isRecording ? Colors.red : Colors.teal,
                    ),
                    child: Icon(
                      _isRecording ? Icons.stop : Icons.mic,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _isRecording
                      ? 'Dang thu... ${_recSeconds}s — bam de dung'
                      : 'Bam de thu am',
                  style: TextStyle(
                    color: _isRecording ? Colors.red : Colors.grey,
                    fontWeight:
                        _isRecording ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          // Chat luong ban thu.
          if (q != null) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Chat luong ban thu',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text('Thoi luong: ${q.seconds.toStringAsFixed(1)}s '
                        '${q.longEnough ? "(du ≥5s)" : "(chua du 5s!)"}'),
                    Text('Muc tieng (RMS): ${q.rms.toStringAsFixed(3)}'),
                    Text('Dinh (peak): ${q.peak.toStringAsFixed(3)}'),
                    Text('Vo tieng: ${q.clippingPercent.toStringAsFixed(1)}% mau'),
                    Text('On nen: ${q.noiseFloor.toStringAsFixed(3)}'),
                    const SizedBox(height: 8),
                    Text(
                      q.verdict,
                      style: TextStyle(
                        color: q.isGood ? Colors.teal : Colors.orange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: _playBack,
                          icon: Icon(
                              _isPlaying ? Icons.stop : Icons.play_arrow),
                          label: Text(_isPlaying ? 'Dung' : 'Nghe lai'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _nameCtl,
                      decoration: const InputDecoration(
                        labelText: 'Ten giong (vd: Giong Me)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _saving ? null : _save,
                        child: Text(_saving ? 'Dang luu...' : 'Luu ban thu'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          // Danh sach ban thu da luu.
          Row(
            children: [
              const Text('Ban thu da luu',
                  style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const Spacer(),
              TextButton(
                onPressed: _showEnrollHelp,
                child: const Text('Enroll nhu the nao?'),
              ),
            ],
          ),
          if (_saved.isEmpty)
            const Text('Chua co ban thu nao.',
                style: TextStyle(color: Colors.grey))
          else
            ..._saved.map((r) => Card(
                  child: ListTile(
                    leading: Icon(
                      r.enrolled ? Icons.check_circle : Icons.mic,
                      color: r.enrolled ? Colors.teal : Colors.orange,
                    ),
                    title: Text(r.name),
                    subtitle: Text(
                      '${r.quality.seconds.toStringAsFixed(1)}s · '
                      '${r.enrolled ? "Da enroll — dung duoc" : "Cho enroll tren PC"}',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await _recorder.deleteRecording(r.slug);
                        await _loadSaved();
                      },
                    ),
                    onTap: () async {
                      // Nghe lai ban thu.
                      await _player.play(DeviceFileSource(r.wavPath));
                    },
                  ),
                )),
        ],
      ),
    );
  }
}

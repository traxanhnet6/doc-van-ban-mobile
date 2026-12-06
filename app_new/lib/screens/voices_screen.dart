import 'package:flutter/material.dart';
import '../models/voice.dart';
import '../services/catalog_service.dart';
import '../widgets/download_cards.dart';
import 'record_voice_screen.dart';

/// Tab "Giong doc": duyet 2.011 giong VieNeu (ten, gioi tinh, nhom ngu dieu).
/// Bam vao 1 giong de xem mo ta day du.
class VoicesScreen extends StatefulWidget {
  const VoicesScreen({super.key});
  @override
  State<VoicesScreen> createState() => _VoicesScreenState();
}

class _VoicesScreenState extends State<VoicesScreen> {
  final _searchCtl = TextEditingController();
  List<Voice> _all = [];
  List<Voice> _shown = [];
  String _genderFilter = 'all';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    _searchCtl.addListener(_applyFilter);
  }

  Future<void> _load() async {
    final all = await CatalogService.voices();
    if (!mounted) return;
    setState(() {
      _all = all;
      _loading = false;
    });
    _applyFilter();
  }

  void _applyFilter() {
    final q = _searchCtl.text.trim().toLowerCase();
    var list = _all;
    if (_genderFilter == 'male') {
      list = list.where((v) => v.isMale).toList();
    } else if (_genderFilter == 'female') {
      list = list.where((v) => !v.isMale).toList();
    }
    if (q.isNotEmpty) {
      list = list
          .where((v) =>
              v.name.toLowerCase().contains(q) ||
              v.desc.toLowerCase().contains(q))
          .toList();
    }
    setState(() => _shown = list.take(200).toList());
  }

  void _showDetail(Voice v) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(v.shortName),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Gioi tinh: ${v.genderLabel}'),
              Text('Nhom ngu dieu: ${v.intonationGroup}'),
              const SizedBox(height: 8),
              Text(v.desc),
              const SizedBox(height: 12),
              const Text(
                'De nghe giong nay doc, hay gan no cho 1 vai o man hinh Doc '
                'roi xuat render-job de PC render bang VieNeu Nano.',
                style: TextStyle(color: Colors.grey),
              ),
            ],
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
    return Scaffold(
      appBar: AppBar(
        title: Text('Giong doc (${_all.length})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.mic),
            tooltip: 'Thu am giong moi',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const RecordVoiceScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // The tai goi giong (2.011 giong) — tai 1 lan ca goi.
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: VoicesDownloadCard(onDownloaded: _load),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchCtl,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Tim giong theo ten, mo ta...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'all', label: Text('Tat ca')),
                ButtonSegment(value: 'male', label: Text('Nam')),
                ButtonSegment(value: 'female', label: Text('Nu')),
              ],
              selected: {_genderFilter},
              onSelectionChanged: (s) {
                setState(() => _genderFilter = s.first);
                _applyFilter();
              },
            ),
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else
            Expanded(
              child: ListView.builder(
                itemCount: _shown.length,
                itemBuilder: (context, i) {
                  final v = _shown[i];
                  return ListTile(
                    leading: CircleAvatar(child: Text(v.isMale ? 'N' : 'Nữ')),
                    title: Text(v.shortName,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${v.genderLabel} · Nhom: ${v.intonationGroup}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _showDetail(v),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

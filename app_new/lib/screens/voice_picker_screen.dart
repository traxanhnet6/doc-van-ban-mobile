import 'package:flutter/material.dart';
import '../models/voice.dart';
import '../services/catalog_service.dart';

/// Chon giong trong 2.011 giong VieNeu: tim theo ten/mo ta, loc theo gioi tinh.
class VoicePickerScreen extends StatefulWidget {
  const VoicePickerScreen({super.key});
  @override
  State<VoicePickerScreen> createState() => _VoicePickerScreenState();
}

class _VoicePickerScreenState extends State<VoicePickerScreen> {
  final _searchCtl = TextEditingController();
  List<Voice> _all = [];
  List<Voice> _shown = [];
  String _genderFilter = 'all'; // all | male | female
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Chon giong (${_all.length} giong)')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchCtl,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Tim theo ten, mo ta, nhom ngu dieu...',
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
                    leading: CircleAvatar(
                      child: Text(v.isMale ? 'N' : 'Nữ'),
                    ),
                    title: Text(v.shortName, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${v.genderLabel} · Nhom: ${v.intonationGroup}\n${v.desc}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    isThreeLine: true,
                    onTap: () => Navigator.of(context).pop(v.name),
                  );
                },
              ),
            ),
          if (!_loading && _shown.length >= 200)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Hien 200 ket qua dau — go them tu khoa de loc hep.',
                  style: TextStyle(color: Colors.grey)),
            ),
        ],
      ),
    );
  }
}

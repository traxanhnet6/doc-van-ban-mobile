import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/update_service.dart';
import '../widgets/download_cards.dart';

/// Cai dat + muc "Cap nhat phan mem".
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _version = '';
  String? _updateStatus;
  UpdateInfo? _update;
  bool _checking = false;
  double _dlProgress = 0;
  bool _downloading = false;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final v = await UpdateService.currentVersion();
    if (mounted) setState(() => _version = v);
  }

  Future<void> _checkUpdate() async {
    setState(() {
      _checking = true;
      _updateStatus = null;
      _update = null;
    });
    try {
      final info = await UpdateService.checkForUpdate();
      if (!mounted) return;
      if (info == null) {
        setState(() => _updateStatus = 'Ban dang dung ban moi nhat ($_version).');
      } else {
        setState(() {
          _update = info;
          _updateStatus = 'Co ban moi: ${info.version}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _updateStatus = 'Khong kiem tra duoc: $e');
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _downloadAndInstall() async {
    final info = _update;
    if (info == null) return;
    if (Platform.isIOS) {
      // iOS khong cai IPA ngoai store — mo TestFlight/App Store.
      setState(() => _updateStatus =
          'iOS khong cai duoc IPA ngoai App Store. Hay cap nhat qua TestFlight/App Store.');
      return;
    }
    if (info.apkUrl.isEmpty) {
      setState(() => _updateStatus = 'Ban moi chua co link tai APK.');
      return;
    }
    setState(() {
      _downloading = true;
      _dlProgress = 0;
    });
    try {
      final dir = await getTemporaryDirectory();
      final savePath = '${dir.path}/doc-van-ban-${info.version}.apk';
      await UpdateService.downloadApk(info.apkUrl, savePath,
          onProgress: (rec, total) {
        if (mounted && total > 0) {
          setState(() => _dlProgress = rec / total);
        }
      });
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _updateStatus = 'Da tai xong. Bam "Mo file APK" de cai dat.';
      });
      // Mo trinh cai dat cua he thong (can quyen cai dat ung dung).
      final uri = Uri.file(savePath);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _updateStatus = 'Tai that bai: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cai dat')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Phien ban hien tai'),
            subtitle: Text(_version.isEmpty ? '...' : _version),
          ),
          const Divider(),
          const Text('Cap nhat phan mem',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text(
            'App kiem tra ban moi tu file version.json tren server. '
            'Android: tai APK moi ve roi mo trinh cai dat (ban tu bam Cai dat). '
            'iOS: cap nhat qua TestFlight/App Store.',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _checking ? null : _checkUpdate,
            icon: const Icon(Icons.system_update),
            label: Text(_checking ? 'Dang kiem tra...' : 'Kiem tra cap nhat'),
          ),
          if (_updateStatus != null) ...[
            const SizedBox(height: 12),
            Text(_updateStatus!),
          ],
          if (_update != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ban moi: ${_update!.version}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    const Text('Co gi moi:',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    Text(_update!.changelog),
                    if (_update!.notes.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(_update!.notes,
                          style: const TextStyle(color: Colors.grey)),
                    ],
                    const SizedBox(height: 12),
                    if (_downloading) ...[
                      LinearProgressIndicator(value: _dlProgress),
                      const SizedBox(height: 8),
                      Text('Dang tai: ${(_dlProgress * 100).toStringAsFixed(0)}%'),
                    ] else
                      FilledButton.icon(
                        onPressed: _downloadAndInstall,
                        icon: const Icon(Icons.download),
                        label: Text(Platform.isIOS
                            ? 'Mo TestFlight/App Store'
                            : 'Tai va cai ban moi'),
                      ),
                  ],
                ),
              ),
            ),
          ],
          const Divider(),
          const Text('Model & Giong doc VieNeu',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text(
            'Tai model + giong 1 lan tu GitHub Release (can mang). Sau do '
            'doc offline hoan toan bang giong VieNeu, khong can copy file tay.',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 8),
          const ModelDownloadCard(),
          const SizedBox(height: 8),
          const VoicesDownloadCard(),
          const Divider(),
          const Text('Gioi han da biet',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text(
            '• Man hinh Doc doc truc tiep bang giong VieNeu (khi model ~124 MB '
            'da tai) — neu chua tai model thi dung giong HE THONG lam fallback. '
            'Bat/tat VieNeu bang cong tac o man hinh Doc.\n'
            '• Giong VieNeu (2.011 giong): 10 giong ship san, con lai tai ca '
            'goi 1 lan (~47,5 MB) o tab Giong doc hoac o day.\n'
            '• Xuat render-job o man hinh Doc de render tren PC (phuong an cu, '
            'giu lam fallback).\n'
            '• iOS: tao file am thanh chi chay khi app mo (background rat han che).\n'
            '• PDF scan/anh (khong co text layer) chua doc duoc — can OCR.',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

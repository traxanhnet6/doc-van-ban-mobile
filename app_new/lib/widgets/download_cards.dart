import 'package:flutter/material.dart';
import '../services/download_service.dart';
import '../services/download_urls.dart';

/// The tai model VieNeu (~124 MB) — dung chung o man Doc, tab Giong doc
/// va man Cai dat. Khi model chua tai: hien nut Tai. Dang tai: hien tien
/// do (%, MB) + nut Huy. Tai xong: bao da dung duoc giong VieNeu.
/// Loi (mat mang, het dung luong, sai checksum): bao ro + nut Thu lai.
class ModelDownloadCard extends StatefulWidget {
  /// Goi sau khi tai xong (de man hinh cha cap nhat trang thai).
  final VoidCallback? onDownloaded;

  const ModelDownloadCard({super.key, this.onDownloaded});

  @override
  State<ModelDownloadCard> createState() => _ModelDownloadCardState();
}

class _ModelDownloadCardState extends State<ModelDownloadCard> {
  bool _checking = true;
  bool _downloaded = false;
  bool _downloading = false;
  bool _cancelRequested = false;
  int _received = 0;
  int _total = 0;
  String _status = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final ok = await DownloadService.isModelDownloaded();
    if (mounted) {
      setState(() {
        _downloaded = ok;
        _checking = false;
      });
    }
  }

  Future<void> _download() async {
    setState(() {
      _downloading = true;
      _cancelRequested = false;
      _error = null;
      _received = 0;
      _total = DownloadUrls.modelZipBytes;
      _status = 'Dang tai model...';
    });
    try {
      final ok = await DownloadService.downloadModel(
        onProgress: (r, t, s) {
          if (!mounted) return;
          setState(() {
            _received = r;
            if (t > 0) _total = t;
            _status = s;
          });
        },
        isCancelled: () => _cancelRequested,
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloaded = ok;
        _status = ok ? 'Da tai xong model — dung duoc giong VieNeu.' : '';
      });
      if (ok) widget.onDownloaded?.call();
    } catch (e) {
      if (!mounted) return;
      final cancelled = e is DownloadCancelledException;
      setState(() {
        _downloading = false;
        _error = cancelled ? 'Da huy tai xuong.' : 'Tai that bai: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 12),
              Text('Dang kiem tra model VieNeu...'),
            ],
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.psychology, color: Colors.teal),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Model VieNeu (~124 MB)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                if (_downloaded)
                  const Chip(
                    label: Text('Da tai',
                        style: TextStyle(color: Colors.white, fontSize: 12)),
                    backgroundColor: Colors.teal,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _downloaded
                  ? 'Model da tai day du — doc duoc bang giong VieNeu ngay tren may (offline).'
                  : 'Chua tai model — app dang doc bang giong he thong. Tai model 1 lan (~124 MB) de doc bang 2.011 giong VieNeu.',
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 8),
            if (_downloading) ...[
              LinearProgressIndicator(
                  value: _total > 0 ? _received / _total : null),
              const SizedBox(height: 4),
              Text(
                _total > 0
                    ? '$_status ${DownloadService.formatBytes(_received)} / ${DownloadService.formatBytes(_total)} (${(_received / _total * 100).toStringAsFixed(0)}%)'
                    : _status,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () =>
                    setState(() => _cancelRequested = true),
                icon: const Icon(Icons.cancel),
                label: const Text('Huy tai'),
              ),
            ] else if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _download,
                icon: const Icon(Icons.refresh),
                label: const Text('Thu lai'),
              ),
            ] else if (!_downloaded) ...[
              FilledButton.icon(
                onPressed: _download,
                icon: const Icon(Icons.download),
                label: const Text('Tai model VieNeu'),
              ),
            ] else ...[
              TextButton.icon(
                onPressed: _download,
                icon: const Icon(Icons.refresh),
                label: const Text('Tai lai model'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The tai goi giong VieNeu (2.011 giong, ~47,5 MB) — dung chung o tab
/// Giong doc va man Cai dat. Tai 1 lan ca goi, giai nen, kiem tra SHA-256
/// tung giong theo manifest.
class VoicesDownloadCard extends StatefulWidget {
  /// Goi sau khi tai xong (de man hinh cha cap nhat trang thai).
  final VoidCallback? onDownloaded;

  const VoicesDownloadCard({super.key, this.onDownloaded});

  @override
  State<VoicesDownloadCard> createState() => _VoicesDownloadCardState();
}

class _VoicesDownloadCardState extends State<VoicesDownloadCard> {
  bool _checking = true;
  int _downloadedCount = 0;
  int _totalCount = 0;
  bool _downloading = false;
  bool _cancelRequested = false;
  int _received = 0;
  int _total = 0;
  String _status = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final s = await DownloadService.voicesStatus();
    if (mounted) {
      setState(() {
        _downloadedCount = s.downloaded;
        _totalCount = s.total;
        _checking = false;
      });
    }
  }

  bool get _complete => _totalCount > 0 && _downloadedCount >= _totalCount;

  Future<void> _download() async {
    setState(() {
      _downloading = true;
      _cancelRequested = false;
      _error = null;
      _received = 0;
      _total = DownloadUrls.voicesZipBytes;
      _status = 'Dang tai giong...';
    });
    try {
      final verified = await DownloadService.downloadVoices(
        onProgress: (r, t, s) {
          if (!mounted) return;
          setState(() {
            _received = r;
            if (t > 0) _total = t;
            _status = s;
          });
        },
        isCancelled: () => _cancelRequested,
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadedCount = verified;
        _status = 'Da tai xong $verified giong.';
      });
      await _check();
      widget.onDownloaded?.call();
    } catch (e) {
      if (!mounted) return;
      final cancelled = e is DownloadCancelledException;
      setState(() {
        _downloading = false;
        _error = cancelled ? 'Da huy tai xuong.' : 'Tai that bai: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 12),
              Text('Dang kiem tra goi giong...'),
            ],
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.record_voice_over, color: Colors.teal),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Goi giong VieNeu (2.011 giong, ~47,5 MB)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                if (_complete)
                  const Chip(
                    label: Text('Da tai',
                        style: TextStyle(color: Colors.white, fontSize: 12)),
                    backgroundColor: Colors.teal,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _totalCount > 0
                  ? 'Da tai $_downloadedCount/$_totalCount giong.'
                      '${_complete ? ' Du giong de doc bang bat ky giong VieNeu nao.' : ' Tai ca goi 1 lan de dung du 2.011 giong (10 giong ship san trong app van dung duoc).'}'
                  : 'Chua co thong tin goi giong.',
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 8),
            if (_downloading) ...[
              LinearProgressIndicator(
                  value: _total > 0 ? _received / _total : null),
              const SizedBox(height: 4),
              Text(
                _total > 0
                    ? '$_status ${DownloadService.formatBytes(_received)} / ${DownloadService.formatBytes(_total)} (${(_received / _total * 100).toStringAsFixed(0)}%)'
                    : _status,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () =>
                    setState(() => _cancelRequested = true),
                icon: const Icon(Icons.cancel),
                label: const Text('Huy tai'),
              ),
            ] else if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _download,
                icon: const Icon(Icons.refresh),
                label: const Text('Thu lai'),
              ),
            ] else if (!_complete) ...[
              FilledButton.icon(
                onPressed: _download,
                icon: const Icon(Icons.download),
                label: const Text('Tai toan bo giong'),
              ),
            ] else ...[
              TextButton.icon(
                onPressed: _download,
                icon: const Icon(Icons.refresh),
                label: const Text('Tai lai goi giong'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

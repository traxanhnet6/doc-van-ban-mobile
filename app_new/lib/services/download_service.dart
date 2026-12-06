import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'download_urls.dart';
import 'vieneu_voice_store.dart';

/// Tien do tai: so byte da nhan / tong so byte (tong = -1 neu server
/// khong bao Content-Length), kem thong bao trang thai hien tai.
typedef DownloadProgress = void Function(
    int received, int total, String status);

/// Huy tai: tra true neu nguoi dung da bam Huy.
typedef IsCancelled = bool Function();

/// Loi khi het dung luong (de UI bao ro thay vi loi chung chung).
class OutOfSpaceException implements Exception {
  final String message;
  const OutOfSpaceException([this.message = 'Het dung luong luu tru.']);
  @override
  String toString() => message;
}

/// Loi khi file tai ve sai checksum.
class ChecksumException implements Exception {
  final String message;
  const ChecksumException([this.message = 'File tai ve bi loi (sai checksum).']);
  @override
  String toString() => message;
}

/// Trang thai goi giong (2.011 giong .vbin).
class VoicesStatus {
  /// So giong .vbin da co tren may (khop manifest).
  final int downloaded;

  /// Tong so giong trong manifest.
  final int total;

  /// Da tai du goi giong chua.
  bool get isComplete => total > 0 && downloaded >= total;

  const VoicesStatus({required this.downloaded, required this.total});
}

/// Tai model + giong VieNeu tu GitHub Release (trong app, khong copy tay).
///
/// Luong tai model:
/// 1. Tai file zip model (~124 MB) ve thu muc tam, hien tien do.
/// 2. Kiem tra SHA-256 cua file zip — sai thi xoa va bao loi (tai lai).
/// 3. Giai nen vao documents/models/vieneu-nano (giai nen tung file mot,
///    khong giu toan bo file giai nen trong RAM).
/// 4. Kiem tra du 4 file model bat buoc, xoa file zip tam.
///
/// Luong tai giong (tuong tu): tai voices-v1.zip (~47,5 MB) -> kiem tra
/// SHA-256 -> giai nen vao documents/voices -> kiem tra manifest + dem
/// so file .vbin + kiem tra SHA-256 tung giong theo manifest.
///
/// Huy tai: truyen [isCancelled] tra true khi nguoi dung bam Huy — service
/// dung giua chung, xoa file tam dang tai do. Tai do thi bam tai lai tu dau
/// (khong ho tro tai tiep tu cho do — GitHub Release redirect qua CDN nen
/// Range resume khong on dinh).
class DownloadService {
  /// Thu muc model (documents/models/vieneu-nano).
  static Future<Directory> get modelDir async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/models/vieneu-nano');
  }

  /// Thu muc giong (documents/voices).
  static Future<Directory> get voicesDir async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/voices');
  }

  /// Model da tai day du (du 4 file .onnx) chua?
  static Future<bool> isModelDownloaded() async {
    final dir = await modelDir;
    for (final name in DownloadUrls.requiredModelFiles) {
      if (!await File('${dir.path}/$name').exists()) return false;
    }
    return true;
  }

  /// Trang thai goi giong: dem so file .vbin tren may so voi manifest.
  /// Manifest uu tien ban day du trong documents/voices, fallback ban
  /// rut gon (10 giong) ship kem asset.
  static Future<VoicesStatus> voicesStatus() async {
    final store = VieNeuVoiceStore();
    final m = await store.manifest();
    final voices = m['voices'];
    var total = 0;
    final expected = <String>{};
    if (voices is List) {
      total = voices.length;
      for (final e in voices) {
        if (e is Map && e['file'] is String) {
          expected.add(e['file'] as String);
        }
      }
    }
    if (total == 0) return const VoicesStatus(downloaded: 0, total: 0);
    final dir = await voicesDir;
    var downloaded = 0;
    if (await dir.exists()) {
      await for (final e in dir.list()) {
        if (e is File && e.path.endsWith('.vbin')) {
          final name = e.path.split('/').last;
          if (expected.contains(name)) downloaded++;
        }
      }
    }
    return VoicesStatus(downloaded: downloaded, total: total);
  }

  /// Tai 1 file tu [url] ve [savePath], hien tien do qua [onProgress].
  /// Tra ve duong dan file. Nem loi neu HTTP != 200, mat mang, het dung
  /// luong, hoac nguoi dung huy ([isCancelled] tra true).
  static Future<String> downloadFile(
    String url,
    String savePath, {
    DownloadProgress? onProgress,
    IsCancelled? isCancelled,
  }) async {
    final client = HttpClient();
    // GitHub Release redirect (302) sang CDN — HttpClient tu theo redirect.
    client.connectionTimeout = const Duration(seconds: 30);
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode != 200) {
        throw HttpException(
            'Tai that bai (HTTP ${res.statusCode})', uri: Uri.parse(url));
      }
      final total = res.contentLength;
      final file = File(savePath);
      await file.parent.create(recursive: true);
      final sink = file.openWrite();
      var received = 0;
      try {
        await for (final chunk in res) {
          if (isCancelled != null && isCancelled()) {
            throw const DownloadCancelledException();
          }
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total, 'Dang tai...');
        }
      } on DownloadCancelledException {
        await sink.close();
        try {
          await file.delete();
        } catch (_) {}
        rethrow;
      } on FileSystemException catch (e) {
        await sink.close();
        if (_isOutOfSpace(e)) throw const OutOfSpaceException();
        rethrow;
      }
      await sink.flush();
      await sink.close();
      return savePath;
    } finally {
      client.close();
    }
  }

  /// Tai + cai dat model VieNeu. Tra ve true neu xong va du 4 file model.
  static Future<bool> downloadModel({
    DownloadProgress? onProgress,
    IsCancelled? isCancelled,
  }) async {
    final tmp = await getTemporaryDirectory();
    final zipPath = '${tmp.path}/vieneu-nano-mobile-v1.zip';
    final zipFile = File(zipPath);
    if (await zipFile.exists()) await zipFile.delete();
    try {
      onProgress?.call(0, DownloadUrls.modelZipBytes, 'Dang tai model...');
      await downloadFile(DownloadUrls.modelZip, zipPath,
          onProgress: (r, t, _) => onProgress?.call(
              r, t > 0 ? t : DownloadUrls.modelZipBytes, 'Dang tai model...'),
          isCancelled: isCancelled);
      // Kiem tra SHA-256 truoc khi giai nen.
      onProgress?.call(DownloadUrls.modelZipBytes,
          DownloadUrls.modelZipBytes, 'Dang kiem tra file tai ve...');
      final ok = await _verifyFileSha256(zipPath, DownloadUrls.modelZipSha256);
      if (!ok) {
        throw const ChecksumException(
            'File model tai ve bi loi (sai checksum) — hay tai lai.');
      }
      // Giai nen vao thu muc model.
      onProgress?.call(0, 0, 'Dang giai nen model...');
      final dir = await modelDir;
      await dir.create(recursive: true);
      await _extractZip(zipPath, dir.path);
      // Kiem tra du 4 file model bat buoc.
      for (final name in DownloadUrls.requiredModelFiles) {
        if (!await File('${dir.path}/$name').exists()) {
          throw Exception('Thieu file model sau khi giai nen: $name');
        }
      }
      return true;
    } finally {
      // Luon xoa file zip tam (du thanh cong hay that bai).
      try {
        if (await zipFile.exists()) await zipFile.delete();
      } catch (_) {}
    }
  }

  /// Tai + cai dat toan bo goi giong (2.011 giong). Tra ve so giong da
  /// kiem tra OK sau khi giai nen.
  static Future<int> downloadVoices({
    DownloadProgress? onProgress,
    IsCancelled? isCancelled,
  }) async {
    final tmp = await getTemporaryDirectory();
    final zipPath = '${tmp.path}/voices-v1.zip';
    final zipFile = File(zipPath);
    if (await zipFile.exists()) await zipFile.delete();
    try {
      onProgress?.call(0, DownloadUrls.voicesZipBytes, 'Dang tai giong...');
      await downloadFile(DownloadUrls.voicesZip, zipPath,
          onProgress: (r, t, _) => onProgress?.call(
              r, t > 0 ? t : DownloadUrls.voicesZipBytes, 'Dang tai giong...'),
          isCancelled: isCancelled);
      // Kiem tra SHA-256 truoc khi giai nen.
      onProgress?.call(DownloadUrls.voicesZipBytes,
          DownloadUrls.voicesZipBytes, 'Dang kiem tra file tai ve...');
      final ok =
          await _verifyFileSha256(zipPath, DownloadUrls.voicesZipSha256);
      if (!ok) {
        throw const ChecksumException(
            'File giong tai ve bi loi (sai checksum) — hay tai lai.');
      }
      // Giai nen vao thu muc giong.
      onProgress?.call(0, 0, 'Dang giai nen giong...');
      final dir = await voicesDir;
      await dir.create(recursive: true);
      await _extractZip(zipPath, dir.path);
      // Kiem tra manifest + SHA-256 tung giong theo manifest.
      final verified = await verifyVoices(onProgress: (done, total) {
        onProgress?.call(done, total, 'Dang kiem tra giong...');
      });
      // Lam moi cache manifest (de cac man hinh thay du 2.011 giong ngay).
      VieNeuVoiceStore.invalidateManifestCache();
      return verified;
    } finally {
      try {
        if (await zipFile.exists()) await zipFile.delete();
      } catch (_) {}
    }
  }

  /// Kiem tra toan bo giong tren may theo manifest (SHA-256 tung file).
  /// Tra ve so giong OK. Dung de kiem tra sau khi giai nen.
  static Future<int> verifyVoices({
    void Function(int done, int total)? onProgress,
  }) async {
    // Doc manifest vua giai nen truc tiep tu file (khong dung cache).
    final dir = await voicesDir;
    final manifestFile = File('${dir.path}/voices-manifest.json');
    if (!await manifestFile.exists()) return 0;
    final Map<String, dynamic> m;
    try {
      m = jsonDecode(await manifestFile.readAsString())
          as Map<String, dynamic>;
    } catch (_) {
      return 0;
    }
    final voices = m['voices'];
    if (voices is! List || voices.isEmpty) return 0;
    var ok = 0;
    var done = 0;
    for (final e in voices) {
      done++;
      if (e is Map && e['file'] is String && e['sha256'] is String) {
        final f = File('${dir.path}/${e['file']}');
        if (await f.exists() &&
            await _verifyFileSha256(f.path, e['sha256'] as String)) {
          ok++;
        }
      }
      if (done % 100 == 0) onProgress?.call(done, voices.length);
    }
    onProgress?.call(done, voices.length);
    return ok;
  }

  /// Giai nen file zip vao [targetPath]. Giai nen tung file mot (lazy):
  /// chi file nao dang ghi moi duoc giai nen, khong giu toan bo file giai
  /// nen trong RAM — quan trong vi model zip ~139 MB.
  static Future<void> _extractZip(String zipPath, String targetPath) async {
    final bytes = await File(zipPath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    final target = Directory(targetPath);
    await target.create(recursive: true);
    for (final file in archive.files) {
      if (!file.isFile) continue;
      // Chan path traversal: chi cho ten file don (khong co ../).
      final name = file.name.replaceAll('\\', '/');
      if (name.contains('..') || name.startsWith('/')) continue;
      final outFile = File('${target.path}/$name');
      await outFile.parent.create(recursive: true);
      // file.content giai nen LAZY — chi file nay duoc giai nen luc nay.
      final content = file.content as List<int>;
      try {
        await outFile.writeAsBytes(content);
      } on FileSystemException catch (e) {
        if (_isOutOfSpace(e)) throw const OutOfSpaceException();
        rethrow;
      }
    }
  }

  /// Tinh SHA-256 cua 1 file (doc streaming) va so voi [expected].
  static Future<bool> _verifyFileSha256(
      String path, String expected) async {
    final digest = await _sha256File(path);
    return digest.toLowerCase() == expected.toLowerCase();
  }

  static Future<String> _sha256File(String path) async {
    final input = File(path).openRead();
    final digest = await sha256.bind(input).first;
    return digest.toString();
  }

  static bool _isOutOfSpace(FileSystemException e) {
    final m = e.message.toLowerCase();
    return m.contains('no space') ||
        m.contains('not enough space') ||
        m.contains('het dung luong') ||
        e.osError?.errorCode == 28; // ENOSPC
  }

  /// Dinh dang so byte thanh chuoi de doc (vd 124,0 MB).
  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

/// Ngoai le: nguoi dung huy tai (bam nut Huy).
class DownloadCancelledException implements Exception {
  const DownloadCancelledException();
  @override
  String toString() => 'Da huy tai xuong.';
}

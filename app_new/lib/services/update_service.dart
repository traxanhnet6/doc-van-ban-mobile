import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// Muc "Cap nhat phan mem".
///
/// Cach hoat dong:
/// - App giu 1 file version.json tren server (mac dinh: GitHub Releases cua
///   repo du an). File chua: version moi nhat, changelog, link tai APK.
/// - Mo muc Cap nhat: app doc version hien tai (package_info_plus), tai
///   version.json, so sanh. Neu co ban moi: hien changelog + nut "Tai ban moi".
/// - Android (cai sideload): tai file APK ve bo nho may, mo trinh cai dat
///   cua he thong (can quyen REQUEST_INSTALL_PACKAGES). Nguoi dung bam
///   "Cai dat" de cap nhat — khong tu cai am tham.
/// - iOS: khong cho cai IPA ngoai App Store (tru khi may da jailbreak hoac
///   dung TestFlight / doanh nghiep). Nut se mo TestFlight/App Store.
/// - Neu khong co mang / khong doc duoc version.json: bao "Khong kiem tra
///   duoc, thu lai sau" (khong crash, khong bao sai la co ban moi).
class UpdateInfo {
  final String version;
  final String changelog;
  final String apkUrl;
  final String notes;
  const UpdateInfo({
    required this.version,
    required this.changelog,
    required this.apkUrl,
    required this.notes,
  });

  factory UpdateInfo.fromJson(Map<String, dynamic> j) => UpdateInfo(
        version: j['version'] as String? ?? '',
        changelog: j['changelog'] as String? ?? '',
        apkUrl: j['apk_url'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
      );
}

class UpdateService {
  /// URL mac dinh cua version.json — Thanh doi thanh link that cua anh
  /// (vi du: https://raw.githubusercontent.com/<user>/<repo>/main/version.json
  ///  hoac file tren Drive). Neu de trong: chi hien phien ban hien tai.
  static const String versionUrl =
      'https://raw.githubusercontent.com/thanh/doc-van-ban/main/version.json';

  static Future<String> currentVersion() async {
    final info = await PackageInfo.fromPlatform();
    return '${info.version}+${info.buildNumber}';
  }

  /// Tra ve UpdateInfo neu co ban moi, null neu dang la ban moi nhat,
  /// throw neu khong kiem tra duoc (het mang / link loi).
  static Future<UpdateInfo?> checkForUpdate() async {
    final current = await currentVersion();
    final res = await http
        .get(Uri.parse(versionUrl))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception('Khong tai duoc thong tin cap nhat (HTTP ${res.statusCode})');
    }
    final info = UpdateInfo.fromJson(
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
    if (_isNewer(info.version, current.split('+').first)) return info;
    return null;
  }

  static bool _isNewer(String latest, String current) {
    List<int> parse(String v) =>
        v.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final l = parse(latest);
    final c = parse(current);
    for (var i = 0; i < l.length && i < c.length; i++) {
      if (l[i] > c[i]) return true;
      if (l[i] < c[i]) return false;
    }
    return l.length > c.length;
  }

  /// Tai file APK ve thu muc tam, tra ve duong dan file.
  static Future<String> downloadApk(String url, String savePath,
      {void Function(int received, int total)? onProgress}) async {
    final req = await HttpClient().getUrl(Uri.parse(url));
    final res = await req.close();
    if (res.statusCode != 200) {
      throw Exception('Tai APK that bai (HTTP ${res.statusCode})');
    }
    final file = File(savePath);
    final sink = file.openWrite();
    var received = 0;
    final total = res.contentLength;
    await for (final chunk in res) {
      sink.add(chunk);
      received += chunk.length;
      onProgress?.call(received, total);
    }
    await sink.close();
    return savePath;
  }
}

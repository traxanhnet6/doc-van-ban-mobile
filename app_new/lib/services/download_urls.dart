/// URL tai model + giong VieNeu (GitHub Release).
///
/// Chi sua 1 cho nay khi doi release moi: [releaseTag] + cac SHA-256 +
/// kich thuoc file. URL tai truc tiep cua asset GitHub Release co dang:
/// https://github.com/<owner>/<repo>/releases/download/<tag>/<ten-file>
class DownloadUrls {
  /// Tag cua GitHub Release chua model + giong.
  static const String releaseTag = 'vieneu-nano-mobile-v1';

  /// Trang release tren GitHub (de nguoi dung xem neu can).
  static const String releasePage =
      'https://github.com/traxanhnet6/doc-van-ban-mobile/releases/tag/vieneu-nano-mobile-v1';

  static const String _base =
      'https://github.com/traxanhnet6/doc-van-ban-mobile/releases/download/$releaseTag';

  /// File zip model VieNeu Nano mobile (~124 MB nen, ~139 MB giai nen).
  /// Chua 4 file .onnx + config.json + constants.npz (nam o muc goc zip).
  static const String modelZip = '$_base/vieneu-nano-mobile-v1.zip';

  /// File zip toan bo 2.011 giong VieNeu dang .vbin (~47,5 MB nen).
  /// Chua 2.011 file .vbin + voices-manifest.json (nam o muc goc zip).
  static const String voicesZip = '$_base/voices-v1.zip';

  /// Manifest day du cua giong (ten, file, size, sha256 tung giong).
  static const String voicesManifest = '$_base/voices-manifest.json';

  /// SHA-256 cua file zip model (tinh luc tao release) — de kiem tra
  /// file tai ve co nguyen ven khong truoc khi giai nen.
  static const String modelZipSha256 =
      '22e6e6beefcb49ba8f5df3cd731c2fbdbb92b922adf029cfc7db15ebc3908b22';

  /// SHA-256 cua file zip giong.
  static const String voicesZipSha256 =
      '2b90f5706347892ddd311dd78eda03a49c7db5305ebefe97e5bbe9b2416b1732';

  /// SHA-256 cua file voices-manifest.json.
  static const String voicesManifestSha256 =
      'ad12524f57f341ec8f7b30d6dbd9f2daf6b69055faa7ce905443ce71bec13c6f';

  /// Kich thuoc file zip (byte) — de hien thi truoc khi tai.
  static const int modelZipBytes = 130403311; // ~124 MB
  static const int voicesZipBytes = 49866608; // ~47,5 MB

  /// Tong so giong trong goi voices-v1.zip.
  static const int totalVoices = 2011;

  /// 4 file model bat buoc phai co sau khi giai nen.
  static const List<String> requiredModelFiles = [
    'text_encoder.fp16.onnx',
    'duration_predictor.int8.onnx',
    'vector_estimator.fp16.onnx',
    'codec_decoder.fp16.onnx',
  ];
}

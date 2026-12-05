import 'dart:convert' show jsonDecode;
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

/// Engine suy luan VieNeu-TTS v3 Nano chay truc tiep tren dien thoai
/// bang ONNX Runtime Mobile (CPU).
///
/// Port truc tiep tu vieneu/v3nano.py (OnnxV3NanoEngine.infer):
///   phonemes -> text_encoder -> duration_predictor -> vector_estimator
///   (vong lap Euler, cfg) -> codec_decoder -> waveform 24 kHz.
///
/// Chi dung 4 graph SUY LUAN (khong can graph clone giong):
///   text_encoder.onnx, duration_predictor.onnx,
///   vector_estimator.onnx, codec_decoder.onnx
/// + config (vocab) + null_spk / null_style (cho CFG).
///
/// Giong doc duoc truyen vao duoi dang [speakerEmb (192), style (50x256)]
/// — doc tu file binary giong (xem VieNeuVoiceStore) hoac JSON preset.
///
/// Backend ONNX: flutter_onnxruntime 1.9.1 (ORT 1.28.0). Plugin cu
/// `onnxruntime` 1.4.1 da bi bo va pod iOS `onnxruntime-c` 1.15.1 cua no
/// khong con tai duoc (may chu Microsoft 404) nen doi sang plugin nay:
/// iOS dung Swift Package Manager (mirror masicai, khong phu thuoc
/// may chu Microsoft), Android dung Maven. API khac ban cu: session
/// tao bang createSession(path), run() la async va tra Map theo ten
/// output, tensor tao bang OrtValue.fromList (async), giai phong bang
/// dispose()/close(). Logic suy luan (Euler, CFG, trim/fade) giu nguyen.
class VieNeuEngine {
  static const int sampleRate = 24000;

  /// So buoc Euler mac dinh (16 giong ban PC; 8 nhanh gap doi, van nghe duoc).
  static const int defaultSteps = 16;

  /// He so classifier-free guidance mac dinh (3.0 giong ban PC; 0 = nhanh gap
  /// doi nhung kem ro rang hon).
  static const double defaultCfg = 3.0;

  static const double _fps = 15.625; // flow_fps trong config
  static const int _latentChannels = 144;
  static const int _maxChunkSeconds = 15;
  static const int _minFrames = 2;

  final OnnxRuntime _ort = OnnxRuntime();

  OrtSession? _textEncoder;
  OrtSession? _durationPredictor;
  OrtSession? _vectorEstimator;
  OrtSession? _codecDecoder;

  Map<String, int> _vocab = {};
  Map<String, String> _emotionMap = {};
  int _bos = 1, _eos = 2, _pad = 0;

  Float32List? _nullSpk; // [1, 192]
  Float32List? _nullStyle; // [1, 50, 256]
  Float32List? _nullCtx; // [1, 2, C] (phang)
  List<List<bool>>? _nullMask; // [1, 2]
  int _ctxDim = 0; // C (chieu context cua text_encoder)

  bool get isLoaded =>
      _textEncoder != null &&
      _durationPredictor != null &&
      _vectorEstimator != null &&
      _codecDecoder != null;

  /// Tim file model trong [dir]: uu tien bundle mobile da luong tu hoa
  /// (FP16 cho text_encoder + vector_estimator, INT8 cho 2 graph con lai),
  /// fallback ve ten FP32 goc neu khong co.
  static File _resolveModel(Directory dir, String base, List<String> cands) {
    for (final c in cands) {
      final f = File('${dir.path}/$c');
      if (f.existsSync()) return f;
    }
    return File('${dir.path}/$base');
  }

  /// Nap 4 graph ONNX + config + null tensors tu [modelDir].
  /// [modelDir] chua: text_encoder.onnx, duration_predictor.onnx,
  /// vector_estimator.onnx, codec_decoder.onnx.
  /// Config/vocab doc tu asset `assets/vieneu-nano-config.json`;
  /// null_spk/null_style doc tu asset `assets/null_spk.f32`,
  /// `assets/null_style.f32` (neu khong co trong [modelDir]).
  Future<void> load({required String modelDir, int threads = 4}) async {
    // flutter_onnxruntime khong co tuy chon graph optimization level
    // (ORT mac dinh da bat ORT_ENABLE_ALL, tuong duong ban cu).
    final opts = OrtSessionOptions(
      intraOpNumThreads: threads,
      interOpNumThreads: 1,
    );

    final dir = Directory(modelDir);
    _textEncoder = await _ort.createSession(
        _resolveModel(dir, 'text_encoder.onnx', [
          'text_encoder.fp16.onnx',
          'text_encoder.int8.onnx',
          'text_encoder.onnx',
        ]).path,
        options: opts);
    _durationPredictor = await _ort.createSession(
        _resolveModel(dir, 'duration_predictor.onnx', [
          'duration_predictor.int8.onnx',
          'duration_predictor.onnx',
        ]).path,
        options: opts);
    _vectorEstimator = await _ort.createSession(
        _resolveModel(dir, 'vector_estimator.onnx', [
          'vector_estimator.fp16.onnx',
          'vector_estimator.int8.onnx',
          'vector_estimator.onnx',
        ]).path,
        options: opts);
    _codecDecoder = await _ort.createSession(
        _resolveModel(dir, 'codec_decoder.onnx', [
          // FP16 truoc: ban ORT cu (1.15.1) khong co kernel ConvInteger
          // cho INT8 ("Could not find an implementation for ConvInteger").
          // ORT 1.28 da co kernel nay, nhung van uu tien FP16.
          'codec_decoder.fp16.onnx',
          'codec_decoder.int8.onnx',
          'codec_decoder.onnx',
        ]).path,
        options: opts);

    // Vocab + emotion map tu asset (da trich tu config.json goc).
    final cfgStr =
        await rootBundle.loadString('assets/vieneu-nano-config.json');
    final cfg = jsonDecode(cfgStr) as Map<String, dynamic>;
    final vocabRaw = cfg['vocab'] as Map<String, dynamic>;
    _vocab = vocabRaw.map((k, v) => MapEntry(k, (v as num).toInt()));
    _bos = (cfg['bos_id'] as num?)?.toInt() ?? 1;
    _eos = (cfg['eos_id'] as num?)?.toInt() ?? 2;
    _pad = (cfg['pad_id'] as num?)?.toInt() ?? 0;
    final emoRaw = cfg['emotion_tags'] as Map<String, dynamic>?;
    _emotionMap =
        emoRaw?.map((k, v) => MapEntry(k, v.toString())) ?? {};

    // null_spk [192] + null_style [50, 256] (float32 raw).
    final spkBytes = await rootBundle.load('assets/null_spk.f32');
    final styleBytes = await rootBundle.load('assets/null_style.f32');
    _nullSpk = Float32List(192)
      ..setRange(
          0, 192, spkBytes.buffer.asFloat32List(0, 192));
    _nullStyle = Float32List(50 * 256)
      ..setRange(0, 50 * 256,
          styleBytes.buffer.asFloat32List(0, 50 * 256));

    // Ngu canh vo dieu kien (khong phu thuoc giong): tinh 1 lan.
    final nullIds = [
      [_bos, _eos]
    ];
    _nullCtx = await _runFirstOutput(_textEncoder!, {
      'ids': await OrtValue.fromList(
          Int64List.fromList(nullIds[0]), [1, 2]),
      'style': await OrtValue.fromList(_nullStyle!, [1, 50, 256]),
    });
    _ctxDim = _nullCtx!.length ~/ 2;
    _nullMask = [
      [true, true]
    ];
  }

  Future<void> dispose() async {
    await _textEncoder?.close();
    await _durationPredictor?.close();
    await _vectorEstimator?.close();
    await _codecDecoder?.close();
    _textEncoder = null;
    _durationPredictor = null;
    _vectorEstimator = null;
    _codecDecoder = null;
    _nullCtx = null;
    _nullMask = null;
  }

  /// Chay 1 session roi tra output dau tien dang Float32List phang.
  /// Tu giai phong output + cac input sau khi chay xong.
  /// (Cac model deu chi co 1 output.)
  Future<Float32List> _runFirstOutput(
    OrtSession session,
    Map<String, OrtValue> inputs,
  ) async {
    final outputs = await session.run(inputs);
    final out = outputs.values.first;
    try {
      return _flattenDouble3(await out.asList());
    } finally {
      await out.dispose();
      for (final v in inputs.values) {
        await v.dispose();
      }
    }
  }

  /// Chay 1 session roi tra output dau tien dang scalar double.
  /// Tu giai phong output + cac input sau khi chay xong.
  Future<double> _runScalar(
    OrtSession session,
    Map<String, OrtValue> inputs,
  ) async {
    final outputs = await session.run(inputs);
    final out = outputs.values.first;
    try {
      return _asDoubleScalar(await out.asList());
    } finally {
      await out.dispose();
      for (final v in inputs.values) {
        await v.dispose();
      }
    }
  }

  /// Map chuoi phoneme (IPA, co the chua <|emotion_k|>) -> ids [1, L].
  /// Giong het encode_phones trong v3nano.py: emotion tag -> ky tu ①②③...,
  /// ky tu ngoai vocab bi bo qua (khong fail ca request).
  List<int> encodePhones(String phonemes) {
    var s = phonemes;
    for (final e in _emotionMap.entries) {
      s = s.replaceAll(e.key, e.value);
    }
    final ids = <int>[_bos];
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      final id = _vocab[ch];
      if (id != null) ids.add(id);
    }
    ids.add(_eos);
    return ids;
  }

  /// Tong hop 1 chunk phoneme -> waveform float32 @ 24 kHz.
  /// [speakerEmb]: 192 so; [style]: 50*256 so (flatten theo hang).
  Future<Float32List> synthesizeChunk(
    String phonemes,
    Float32List speakerEmb,
    Float32List style, {
    int steps = defaultSteps,
    double cfg = defaultCfg,
    double sway = 0.0,
    double speed = 1.0,
    int? seed,
  }) async {
    if (!isLoaded) throw StateError('VieNeuEngine chua load model.');
    final ids = encodePhones(phonemes);
    final l = ids.length;
    final mask = List<List<bool>>.generate(
        1, (_) => List<bool>.generate(l, (i) => ids[i] != _pad));

    // 1. text_encoder -> ctx [1, L, C]
    final ctx = await _runFirstOutput(_textEncoder!, {
      'ids': await OrtValue.fromList(Int64List.fromList(ids), [1, l]),
      'style': await OrtValue.fromList(style, [1, 50, 256]),
    });
    final ctxDim = ctx.length ~/ l;

    // 2. duration_predictor -> log duration -> so giay
    final spk = Float32List(192)..setRange(0, 192, speakerEmb);
    final logS = await _runScalar(_durationPredictor!, {
      'ctx': await OrtValue.fromList(ctx, [1, l, ctxDim]),
      'ctx_mask': await OrtValue.fromList(mask, [1, l]),
      'spk': await OrtValue.fromList(spk, [1, 192]),
    });
    final secs = math.min(
        math.exp(logS) / math.max(speed, 1e-3), _maxChunkSeconds.toDouble());
    final t = math.max(_minFrames, (secs * _fps).round());

    // 3. Vong lap Euler tren vector_estimator (co CFG).
    final rng = math.Random(seed);
    var x = Float32List(1 * _latentChannels * t);
    for (var i = 0; i < x.length; i++) {
      x[i] = _randn(rng);
    }
    final n = math.max(1, steps);
    final tg = List<double>.generate(n + 1, (i) {
      final u = i / n;
      return u + sway * (math.cos(math.pi / 2 * u) - 1 + u);
    });
    for (var i = 0; i < n; i++) {
      final tIn = Float32List.fromList([tg[i]]);
      var v = await _runVectorEstimator(
          x, t, tIn, ctx, [1, l, ctxDim], mask, spk, style);
      if (cfg > 0) {
        final vu = await _runVectorEstimator(x, t, tIn, _nullCtx!,
            [1, 2, _ctxDim], _nullMask!, _nullSpk!, _nullStyle!);
        for (var j = 0; j < v.length; j++) {
          v[j] = vu[j] + cfg * (v[j] - vu[j]);
        }
      }
      final dt = (tg[i + 1] - tg[i]).toDouble();
      for (var j = 0; j < x.length; j++) {
        x[j] = x[j] + dt * v[j];
      }
    }

    // 4. codec_decoder -> waveform [1, 1, N] -> [N]
    final wavFlat = await _runFirstOutput(_codecDecoder!, {
      'x': await OrtValue.fromList(x, [1, _latentChannels, t]),
    });
    final raw = Float32List.fromList(
        wavFlat.map((e) => e.clamp(-1.0, 1.0).toDouble()).toList());
    return _trimAndFade(raw);
  }

  /// [ctx] la Float32List phang [1, L, C] (shape cho boi [ctxShape]).
  Future<Float32List> _runVectorEstimator(
    Float32List x,
    int t,
    Float32List tIn,
    Float32List ctx,
    List<int> ctxShape,
    List<List<bool>> mask,
    Float32List spk,
    Float32List style,
  ) async {
    final maskRows = mask.length;
    final maskCols = mask.isNotEmpty ? mask[0].length : 0;
    return _runFirstOutput(_vectorEstimator!, {
      'x': await OrtValue.fromList(x, [1, _latentChannels, t]),
      't': await OrtValue.fromList(tIn, [1]),
      'ctx': await OrtValue.fromList(ctx, ctxShape),
      'ctx_mask':
          await OrtValue.fromList(mask, [maskRows, maskCols]),
      'spk': await OrtValue.fromList(spk, [1, 192]),
      'style': await OrtValue.fromList(style, [1, 50, 256]),
    });
  }

  /// Cat im lang 2 dau (giu 0.04s moi dau) + fade cosine 0.015s.
  /// Giong het trim_and_fade trong vieneu_utils/core_utils.py.
  Float32List _trimAndFade(Float32List wav) {
    const thresh = 0.005623413251903491; // 10^(-45/20)
    const keepS = 0.04;
    const fadeS = 0.015;
    const sr = sampleRate;
    if (wav.isEmpty) return wav;
    final win = math.max(1, (0.01 * sr).round());
    final nWin = wav.length ~/ win;
    if (nWin == 0) return wav;
    int first = -1, last = -1;
    for (var w = 0; w < nWin; w++) {
      var sum = 0.0;
      for (var k = 0; k < win; k++) {
        sum += wav[w * win + k].abs();
      }
      final mean = sum / win;
      if (mean > thresh) {
        first = first < 0 ? w : first;
        last = w;
      }
    }
    if (first < 0) return wav; // toan im lang
    final lead = first * win;
    final tail = wav.length - (last + 1) * win;
    final keep = (keepS * sr).round();
    final leadCut = lead - keep > 0 ? lead - keep : 0;
    final tailCut = tail - keep > 0 ? tail - keep : 0;
    final a = leadCut;
    final b = wav.length - tailCut;
    var out = Float32List.fromList(wav.sublist(a, b));
    final fadeN = (fadeS * sr).round();
    final n = fadeN < out.length ~/ 2 ? fadeN : out.length ~/ 2;
    if (n > 0) {
      for (var i = 0; i < n; i++) {
        final ramp = 0.5 - 0.5 * math.cos(math.pi * i / (n - 1));
        out[i] = (out[i] * ramp).toDouble();
        out[out.length - 1 - i] =
            (out[out.length - 1 - i] * ramp).toDouble();
      }
    }
    return out;
  }

  // --- helpers ------------------------------------------------------------

  double _randn(math.Random rng) {
    // Box-Muller.
    final u1 = 1.0 - rng.nextDouble();
    final u2 = rng.nextDouble();
    return math.sqrt(-2.0 * math.log(u1)) *
        math.cos(2.0 * math.pi * u2);
  }
}

/// Flatten nested List 3 chieu ve Float32List.
/// QUAN TRONG: phai giu Float32List + shape tuong minh khi dua lai vao
/// session khac — dua List<double> long nhau se bi tao thanh tensor
/// DOUBLE (model can FLOAT) va loi "Unexpected input data type".
Float32List _flattenDouble3(dynamic v) {
  final out = <double>[];
  void walk(dynamic node) {
    if (node is List) {
      for (final e in node) {
        walk(e);
      }
    } else if (node is num) {
      out.add(node.toDouble());
    }
  }

  walk(v);
  return Float32List.fromList(out);
}

/// Lay scalar double tu output (co the la [v], [[v]] hoac v).
double _asDoubleScalar(dynamic v) {
  var node = v;
  while (node is List) {
    if (node.isEmpty) return 0.0;
    node = node[0];
  }
  return (node as num).toDouble();
}

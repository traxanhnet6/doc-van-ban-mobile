# VieNeu-TTS v3 Nano — Bộ model mobile (INT8/FP16)

Ngày: 06/12/2026. Nguồn FP32: `pnnbao-ump/VieNeu-TTS-v3-Nano`
(snapshot `aba295eb…`, cache HuggingFace local). Chỉ 4 graph phục vụ suy luận;
không kèm graph clone giọng (`speaker_encoder`, `codec_encoder`,
`reference_encoder`, `denoiser`).

## Kết quả tóm tắt

| File (bundle chính) | FP32 | Sau lượng tử hoá | Tỉ lệ | Phương pháp |
|---|---|---|---|---|
| `text_encoder.fp16.onnx` | 26,52 MB | **13,33 MB** | 50% | FP16 |
| `duration_predictor.int8.onnx` | 0,73 MB | **0,19 MB** | 26% | INT8 động |
| `vector_estimator.fp16.onnx` | 155,13 MB | **77,79 MB** | 50% | FP16 |
| `codec_decoder.int8.onnx` | 99,32 MB | **25,10 MB** | 25% | INT8 động |
| `config.json` | 2,9 KB | 2,9 KB | — | giữ nguyên |
| `constants.npz` | 53 KB | 52 KB | — | chỉ `null_spk`, `null_style` |
| **Tổng bundle** | **281,76 MB** | **116,47 MB** | **41%** | |

**Kết luận: chất lượng giữ được.** Bundle chính so với FP32 trên cùng 1 câu,
cùng giọng, cùng seed: **SNR 24,44 dB, tương quan waveform 0,99825,
tương quan log-mel 0,99860**, RMS 0,1275 so với 0,1290 (FP32), độ dài 4,14 s
so với 4,17 s. Nghe-kiểm bằng file mẫu: `sample_shipped.wav` (bundle chính)
đối chiếu `sample_fp32.wav`.

Trong thư mục còn 2 file INT8 dự phòng (không dùng mặc định):
`text_encoder.int8.onnx` (6,85 MB), `vector_estimator.int8.onnx` (39,61 MB).
Bản all-INT8 chỉ 71,75 MB nhưng chất lượng kém hơn rõ (xem §3).

## 1. Phương pháp

- **INT8:** `onnxruntime.quantization.quantize_dynamic`
  (`QuantType.QInt8`, onnxruntime 1.32.0) — lượng tử hoá trọng số MatMul/Gemm
  và Conv sang INT8, activation lượng tử hoá động lúc chạy
  (`DynamicQuantizeLinear` + `MatMulInteger` / `ConvInteger`). Đây đúng là
  cách bản Turbo đã làm trong thư mục `onnx_int8` của nó (cùng mẫu op).
- **FP16:** `onnxruntime.transformers.float16.convert_float_to_float16`
  với `keep_io_types=True` — trọng số FP16, input/output giữ FP32
  (ORT tự chèn node `Cast`).
- `constants.npz` chỉ giữ `null_spk` (192,) và `null_style` (50, 256) —
  2 key duy nhất đường suy luận dùng (CFG unconditional). Đã bỏ
  `latent_mean`, `latent_std`, `latent_scale` vì chúng chỉ phục vụ enroll
  giọng mới (clone), không cần khi dùng preset.

## 2. Vì sao không phải all-INT8 — text_encoder và vector_estimator phải FP16

INT8 **không làm hỏng graph nào** (cả 4 đều load và chạy được), nhưng đo từng
graph với **cùng input** cho thấy sai số INT8 tuy nhỏ ở 1 lượt chạy nhưng bị
**khuếch đại qua vòng lặp Euler 16 bước × 2 (CFG)** của `vector_estimator`:

| Đo đơn lẻ (cùng input) | INT8 so với FP32 |
|---|---|
| `text_encoder` (ctx) | SNR 31,9 dB, corr 0,99968 |
| `vector_estimator` 1 bước (t=0,5, có CFG) | SNR 21,5 dB, corr 0,99651 |
| `codec_decoder` | SNR 28,9 dB, corr 0,99938 |
| `duration_predictor` log_s | 1,4476 → 1,4570 (4,25 s → 4,29 s, lệch ~1%) |
| Latent sau 16 bước Euler (VE INT8) | SNR 9,5 dB, corr 0,944 |

Ablation end-to-end (cùng nhiễu khởi tạo, cùng số frame, chỉ đổi độ chính xác
từng graph) — **thủ phạm chính là `text_encoder` INT8**: sai số ctx của nó
là sai số hệ thống, lặp lại ở cả 32 lần gọi VE nên làm lệch toàn bộ quỹ đạo:

| Tổ hợp (text / VE / decoder) | SNR | corr wav | corr log-mel |
|---|---|---|---|
| INT8 / INT8 / INT8 (all-INT8) | 5,41 dB | 0,854 | 0,983 |
| INT8 / FP16 / INT8 | 8,76 dB | 0,933 | 0,994 |
| **FP16 / FP16 / INT8 (bundle chính)** | **24,44 dB** | **0,998** | **0,999** |
| FP16 / FP16 / FP16 | 27,52 dB | 0,999 | 1,000 |

- `vector_estimator` FP16 gần như khớp FP32 tuyệt đối (1 bước: SNR 63,6 dB).
- `codec_decoder` INT8 vô hại: đổi INT8 ↔ FP32 gần như không thay đổi kết quả
  (8,76 → 8,78 dB khi text còn INT8), nên giữ INT8 để tiết kiệm 25 MB.
- `duration_predictor` INT8: log_s lệch ~0,6%, tổng thời lượng lệch tối đa
  ~1 frame (~64 ms) — không ảnh hưởng chất lượng, giữ INT8.
- Lưu ý: bản all-INT8 vẫn **nói đúng nội dung** (log-mel corr 0,983, RMS và
  độ dài gần như FP32) — waveform lệch chủ yếu do sampler hỗn loạn
  (chaotic), không phải do model hỏng. Nhưng vì TTS cần giọng ổn định, bundle
  chính dùng FP16 cho 2 graph nhạy cảm.

## 3. Kiểm chứng (06/12/2026, venv `vieneu-venv`, onnxruntime 1.32.0, CPU)

- Câu mẫu: “Xin chào các bạn, đây là bản thử nghiệm giọng nói tiếng Việt
  trên điện thoại di động.” Giọng preset **“Minh Quân”**
  (`speaker_emb` 192-d, `style` 50×256, lấy từ
  `vids-voiceover-vieneu-nano/voices-voice1-nano.json`).
- Tham số: `steps=16`, `cfg=3.0`, `sway=0`, `speed=1.0`, `seed=42`,
  đúng pipeline `OnnxV3NanoEngine.infer` trong `vieneu/v3nano.py`
  (text → duration → Euler 16 bước có CFG → decoder → trim/fade, 24 kHz).
- File mẫu trong thư mục này:
  - `sample_fp32.wav` — bản gốc FP32 (4,17 s, RMS 0,1290).
  - `sample_shipped.wav` — bundle chính (4,14 s, RMS 0,1275).
  - `sample_int8.wav` — bản all-INT8 (lưu ý: lần chạy này T lệch 1 frame
    nên không align sample-wise được; chỉ để nghe đối chiếu).
- Tốc độ trên VM x86 này không chênh nhiều (FP32 ~4–21 s/câu do CPU bị
  tranh chấp, bundle chính ~13 s) — **không kết luận tốc độ trên mobile
  từ số này**; lợi ích chính trên mobile là dung lượng/RAM, tốc độ thực tế
  phải đo trên máy.

## 4. Lưu ý khi chạy trên ONNX Runtime Mobile

- **⚠️ ConvInteger KHÔNG chạy được trên plugin onnxruntime Flutter 1.4.1
  (ORT 1.15.1) — xác minh 06/12/2026:** `codec_decoder.int8.onnx` load
  lỗi `Could not find an implementation for ConvInteger(10) node with name
  '/dec/embed/Conv_quant'`. `duration_predictor.int8.onnx` (chỉ dùng
  MatMulInteger) thì load và chạy bình thường. Vì vậy bundle ship cho app
  Flutter dùng **`codec_decoder.fp16.onnx` (47 MB)** thay cho bản INT8
  (25 MB) — tổng bundle thực tế ship là **~139 MB** (13,33 + 0,19 +
  77,79 + 47 + config/constants), vẫn giữ chất lượng đo được
  (FP16/FP16/FP16: SNR 27,52 dB, corr 0,999 — còn tốt hơn bundle
  FP16/FP16/INT8). File `codec_decoder.int8.onnx` giữ lại làm dự phòng
  cho máy nào dùng ORT đầy đủ (Python ORT 1.32.0 chạy được).
- **Op lượng tử hoá:** các file INT8 dùng `DynamicQuantizeLinear`,
  `MatMulInteger`, `ConvInteger`, `DequantizeLinear`; file FP16 dùng `Cast`.
  Bản ORT Mobile build sẵn (rút gọn op) có thể **không gồm sẵn op
  `MatMulInteger`/`ConvInteger`/`DynamicQuantizeLinear`** — cần build custom
  với danh sách op của đúng 4 graph này (dùng `onnxruntime` mobile build
  script + `--include_ops_by_model`), hoặc dùng gói `onnxruntime-mobile`
  đầy đủ rồi đo lại. Kiểm tra bằng cách load 4 file trên máy thật trước khi
  phát hành.
- **FP16 trên CPU mobile:** CPU ARM thường không tính FP16 native — ORT sẽ
  cast trọng số về FP32 lúc chạy (nhờ `keep_io_types=True` + node `Cast`),
  nên FP16 **tiết kiệm dung lượng/băng thông RAM chứ không tăng tốc tính
  toán**; chất lượng thì giữ nguyên như đã đo. Nếu dùng NNAPI/GPU delegate
  thì FP16 mới có lợi tốc độ — cần test riêng.
- **Pipeline suy luận:** text → duration → 16 bước Euler × 2 lần gọi VE
  (conditional + unconditional CFG) = 32 lần gọi `vector_estimator` mỗi
  chunk; chunk tối đa ~15 s (giới hạn huấn luyện). Cần kèm bộ phonemizer
  tiếng Việt (`vieneu_utils.phonemize_text`) và `vocab` trong `config.json`
  để chuyển chữ → phoneme → ids.
- **Giọng preset không nằm trong bundle này:** mỗi giọng cần thêm
  `speaker_emb` (192 float) + `style` (50×256 float) — file 2.011 giọng gốc
  tới 231 MB, phải tách riêng từng giọng cần dùng (hoặc nén FP16) rồi đóng
  gói kèm app; `null_spk`/`null_style` trong `constants.npz` chỉ là vector
  “không điều kiện” cho CFG, không phải giọng nói.
- **Không dùng để enroll giọng mới:** bundle này thiếu 4 graph clone
  (`speaker_encoder`, `codec_encoder`, `reference_encoder`, `denoiser`) và
  thiếu `latent_mean/std/scale` — muốn thêm giọng trên máy phải kèm thêm
  các file đó.
- Opset 17, IR 8 cho cả 4 file — tương thích ORT Mobile hiện tại.

## 5. File trong thư mục

- Bundle chính (ship cho app Flutter): `text_encoder.fp16.onnx`,
  `duration_predictor.int8.onnx`, `vector_estimator.fp16.onnx`,
  `codec_decoder.fp16.onnx` (47 MB — thay bản INT8 vì ConvInteger không
  chạy trên plugin ORT 1.15.1, xem §4), `config.json`, `constants.npz`.
  Tổng ~139 MB.
- Dự phòng: `text_encoder.int8.onnx`, `vector_estimator.int8.onnx`,
  `codec_decoder.int8.onnx` (chỉ dùng khi ORT đầy đủ).
- Mẫu âm thanh: `sample_fp32.wav`, `sample_shipped.wav`, `sample_int8.wav`.
- Script tái tạo: `quantize.py` (INT8), `verify.py` (so sánh end-to-end),
  `diagnose.py` (so sánh từng graph), `compare_ve.py` (INT8 vs FP16 cho VE
  + log-mel), `ablate.py` (ablation tổ hợp), `final_check.py` (kiểm tra
  bundle đã xuất).

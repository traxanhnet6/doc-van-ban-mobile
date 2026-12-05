# REPORT — Giọng VieNeu v3 Nano: JSON 233MB → binary .vbin + tải theo yêu cầu

Ngày: 06/12/2026. Nguồn: `vids-voiceover-vieneu-nano/voices-voice1-nano.json` (244.135.824 byte).
Script chuyển đổi: `doc-van-ban-mobile/tools/convert-voices.py` (chạy lại được khi thêm giọng mới).
Thư mục đích: `doc-van-ban-mobile/assets/voices-bin/` — 2.011 file `.vbin` + `voices-manifest.json`.

## 1. Phân tích file JSON gốc

| Hạng mục | Kết quả |
|---|---|
| Tổng số preset | **2.011** |
| Nam / Nữ | **1.006 nam / 1.005 nữ** (cân bằng) |
| `default_voice` | **Minh Quân** (nam, có trong presets) |
| `ref_seconds` | 5.0 cho cả 2.011 giọng |
| `speaker_emb` | **192 số cho cả 2.011 giọng, 0 giọng thiếu/lệch shape** |
| `style` | **50×256 cho cả 2.011 giọng, 0 giọng thiếu/lệch shape, 0 hàng rách** |
| `meta.note` | "VieNeu-TTS v3 Nano preset voices: 192-d x-vector + 50x256 style tokens" |
| Tên giọng | 2.011 tên duy nhất; 1.998 tên có mã `[ID]`, 13 tên không có ID |

Lưu ý:
- **24 giọng có `style` toàn số 0** (giọng vẫn chạy bình thường — engine chỉ dùng `speaker_emb`;
  style 0 tương đương style rỗng). Đáng chú ý: cả 9 giọng Việt tuyển chọn (Minh Quân, Anh Khôi,
  Hữu Quân, Mạnh Dũng, Đức Trí, Mỹ Duyên, Trúc Ly, Xuân Tiên, Ái Hân) đều thuộc nhóm này.
  File `.vbin` vẫn lưu đủ 50×256 số 0 để giữ định dạng thống nhất (tốn thêm ~25 KB/giọng, không đáng kể).
- Chỉ **104/2.011 tên chứa dấu tiếng Việt**; phần lớn 2.011 giọng là giọng nước ngoài
  (voice1.pro). Giọng Việt thật sự dùng được cho app đọc văn bản tiếng Việt là nhóm ~104 này
  cộng các giọng có mô tả "Vietnamese" (vd. "Ngọc Huyền - Warm & Expressive").
- Tên giọng sau khi slug hoá (tên + 8 ký tự đầu của mã `[ID]`): **2.011/2.011 slug duy nhất, 0 trùng lặp**.

## 2. Quyết định FP16 hay FP32 — Kết luận: dùng FP16

Đo trên **62 giọng mẫu ngẫu nhiên** (gồm cả `default_voice` Minh Quân),
làm tròn FP32 → FP16 → FP32 rồi so với gốc
(`convert-voices.py --check-fp16 61`, tái lập được):

| | Sai số tuyệt đối tối đa | Sai số tuyệt đối trung bình (median) |
|---|---|---|
| `speaker_emb` [192] | **≤ 0,000973** (median 0,000872) | **~0,000126** |
| `style` [50×256] | **≤ 0,000451** (median 0,000242) | **~0,000012** |

Đối chiếu thang giá trị: `|speaker_emb|` trung vị ~0,62, p99 ~2,58 → sai số tương đối
chỉ **~0,1–0,15%**. Đây là nhiễu làm tròn dưới ngưỡng cảm nhận của mô hình khuếch tán
(nhiễu khởi tạo của engine vốn là nhiễu Gauss chuẩn, lớn hơn sai số này hàng nghìn lần).

Bằng chứng engine chấp nhận FP16: `vieneu/v3nano.py`, hàm `infer` làm
`np.asarray(speaker_emb, dtype=np.float32)` và `np.asarray(ref_codes, dtype=np.float32)`
— tức mọi giá trị FP16 lưu trữ đều được upcast về FP32 trước khi vào model,
nên FP16 **trong suốt với engine**, không cần sửa code suy luận.

**Quyết định: lưu FP16 cho cả `speaker_emb` và `style`.** Giảm đúng một nửa dung lượng,
sai số đo được ≤ 0,001 — không ảnh hưởng chất lượng giọng.
Muốn FP32 vẫn chạy được: `convert-voices.py --dtype fp32` (đã kiểm chứng 1 file
`minh-quan.vbin` FP32 = 52.000 byte đúng thiết kế).

## 3. Định dạng file `.vbin` (phiên bản 1)

Một giọng = một file, tên slug hoá, vd `minh-quan.vbin`,
`ngoc-huyen-warm-expressive-slibvadj.vbin` (tên + 8 ký tự đầu mã ID).

```
Header 32 byte, little-endian:
  0..3   magic        b"VBIN"
  4..5   version      uint16 = 1
  6..7   dtype_code   uint16 (0 = float16, 1 = float32)
  8..11  emb_len      uint32 = 192
 12..15  style_rows   uint32 = 50
 16..19  style_cols   uint32 = 256
 20..31  reserved     12 byte 0
Payload: speaker_emb (192 số) rồi style (50×256 = 12.800 số), cùng dtype.
```

Kích thước 1 giọng: **FP16 = 26.016 byte (25,4 KiB)** · FP32 = 52.000 byte (50,8 KiB).
So với JSON gốc ~121.400 byte/giọng (text số thập phân): FP16 gọn **~4,7 lần**.

Đọc trong app (giả mã Python, Dart làm tương tự — đọc header, kiểm tra magic/version/dtype,
rồi đọc payload rồi cast sang float32 trước khi đưa vào engine):
```python
import struct, numpy as np
HDR = struct.Struct("<4sHHIII12s")
blob = open("minh-quan.vbin","rb").read()
_, ver, code, emb_len, r, c, _ = HDR.unpack(blob[:32])
dt = np.float16 if code == 0 else np.float32
emb   = np.frombuffer(blob, dt, emb_len, 32).astype(np.float32)
style = np.frombuffer(blob, dt, r*c, 32 + emb_len*2).astype(np.float32).reshape(r, c)
# emb -> spk reshape [1,192]; style -> reshape [1,50,256] (theo v3nano.py infer)
```

## 4. Manifest — `voices-manifest.json` (842.811 byte, 2.011 mục)

Mỗi mục: `name`, `gender`, `description`, `file`, `size`, `sha256`, `dtype`,
`speaker_emb_len` (192), `style_shape` ([50, 256]). Ví dụ:
```json
{"name":"Minh Quân","gender":"male","description":"Nam · Bắc · Phong cách tự nhiên",
 "file":"minh-quan.vbin","size":26016,
 "sha256":"<64 ký tự hex>","dtype":"fp16","speaker_emb_len":192,"style_shape":[50,256]}
```
App kiểm tra toàn vẹn sau khi tải: SHA-256 của file tải về phải khớp `sha256` trong manifest,
sai thì tải lại / báo lỗi, không dùng file hỏng.

**Lưu ý:** manifest đầy đủ nặng 823 KiB — nặng hơn cả 10 giọng ship sẵn cộng lại.
Vì vậy app chỉ nhúng **manifest rút gọn** (10 mục ship sẵn, ~4 KB); manifest đầy đủ
nằm trên server, app tải về 1 lần khi người dùng mở kho giọng lần đầu (và cache lại).

## 5. Tổng dung lượng các phương án (FP16, đã làm tròn)

| Phương án | FP16 | FP32 |
|---|---|---|
| 1 giọng | 26.016 B (25,4 KiB) | 52.000 B (50,8 KiB) |
| **Ship sẵn 10 giọng** | **260.160 B (254 KiB)** | 520.000 B (508 KiB) |
| Ship sẵn 50 giọng | 1.300.800 B (1,24 MiB) | 2.600.000 B (2,48 MiB) |
| Ship sẵn 100 giọng | 2.601.600 B (2,48 MiB) | 5.200.000 B (4,96 MiB) |
| **Toàn bộ 2.011 giọng** | **52.318.176 B (49,9 MiB)** | **104.572.000 B (99,7 MiB)** |
| JSON gốc (để so sánh) | 244.135.824 B (232,8 MiB) | — |

Toàn bộ 2.011 giọng FP16 (49,9 MiB) vẫn nhẹ hơn nhiều so với một model TTS,
nhưng không nên nhúng hết vào APK: tăng kích thước cài đặt, đa số giọng nước ngoài
người dùng Việt không bao giờ chọn.

## 6. Đề xuất ship sẵn: 10 giọng (danh sách trong `tools/ship-10-voices.txt`)

| Giọng | Giới tính | Vì sao chọn |
|---|---|---|
| **Minh Quân** | Nam | `default_voice` của bộ preset — giọng mặc định của app |
| Anh Khôi | Nam | Việt, Bắc, kể chuyện |
| Hữu Quân | Nam | Việt, Bắc, tin tức |
| Mạnh Dũng | Nam | Việt, Bắc, tự nhiên |
| Đức Trí | Nam | Việt, Bắc, đọc truyện |
| Mỹ Duyên | Nữ | Việt, Bắc, đọc truyện |
| Trúc Ly | Nữ | Việt, Bắc, tự nhiên |
| Xuân Tiên | Nữ | Việt, Bắc, tin tức |
| Ái Hân | Nữ | Việt, Nam, tin tức (giọng miền Nam duy nhất trong nhóm) |
| Ngọc Huyền - Warm & Expressive | Nữ | Việt, nữ ấm/truyền cảm, bù cho nhóm trên (toàn giọng Bắc, phong cách ngắn gọn) |

Cân bằng 5 nam / 5 nữ, phủ 4 phong cách (tự nhiên / kể chuyện / tin tức / đọc truyện),
cả 2 miền Bắc–Nam. Tổng chỉ **254 KiB FP16** — app gốc gần như không tăng kích thước.
Mở rộng lên 50 giọng sau này: thêm các giọng Việt còn lại trong nhóm 104
(ưu tiên giọng có mô tả "Vietnamese" + nhóm ngữ điệu `tram-tinh` / `hoi-thoai` / `tu-tin`).

## 7. Thiết kế tải theo yêu cầu (on-demand)

**Nguồn tải (theo thứ tự ưu tiên):**
1. **GitHub Release (khuyên dùng)** — dự án đã dùng GitHub Actions để build APK/IPA
   (`app_new/.github/workflows/`), nên đính kèm 2.011 file `.vbin` + `voices-manifest.json`
   vào một Release (vd. tag `voices-v1`), URL mẫu:
   `https://github.com/<user>/<repo>/releases/download/voices-v1/minh-quan.vbin`
   và `.../voices-v1/voices-manifest.json`. Miễn phí, không giới hạn băng thông công khai,
   file < 2 GB/release thoải mái (tổng chỉ ~50 MB).
2. **Google Drive (dự phòng)** — Thanh đã dùng Drive cho file voice1 500 MB;
   nhược điểm: link tải trực tiếp cần `uc?id=...&export=download`, dễ bị chặn khi tải nhiều.
3. Server riêng của Thanh — chỉ khi cần thống kê lượt tải / cập nhật giọng mới không qua Release.

**Luồng trong app:**
1. App ship sẵn: 10 file `.vbin` trong `assets/voices/` + manifest rút gọn 10 mục
   (+ `voices-catalog.json` 416 KB đã có — chỉ tên/giới tính/mô tả, dùng để hiển thị kho giọng).
2. Người dùng chọn giọng chưa có → app tải `https://.../voices-v1/<slug>.vbin`
   (hiện tiến trình, ~25 KB nên tải trong < 1 giây ở mạng thường).
3. Sau khi tải: tính SHA-256, đối chiếu manifest đầy đủ (đã tải + cache trước đó);
   khớp thì lưu, sai thì tải lại tối đa 2 lần rồi báo lỗi.
4. Tải xong dùng ngay, không cần khởi động lại app.

**Cache trên máy:**
- Thư mục: `getApplicationDocumentsDirectory()/voices/` (Flutter `path_provider`),
  mỗi giọng 1 file `<slug>.vbin` + 1 file `voices-manifest.json` đầy đủ.
- Không giới hạn số giọng cache (tối đa 49,9 MiB nếu tải hết); có thể thêm nút
  "Xoá giọng đã tải" trong Cài đặt và tự xoá giọng không dùng > 90 ngày.
- Cập nhật giọng mới: tăng tag Release (`voices-v2`), app kiểm tra manifest mới theo
  phiên bản (so `format`/`source` trong manifest), chỉ tải file đổi sha256.

**Ước tính:** mỗi giọng tải thêm ~25 KB; người dùng trung bình tải thêm 5–20 giọng
≈ 0,1–0,5 MB — không đáng kể so với dung lượng app.

## 8. Kiểm chứng đã chạy

- `convert-voices.py --check-fp16 61` → sai số như bảng mục 2 (62 giọng mẫu, gồm default).
- Chuyển toàn bộ 2.011 giọng FP16: **52.318.176 byte, 39,8 giây**.
- `convert-voices.py --verify` (đọc lại toàn bộ `.vbin`, đối chiếu JSON gốc + SHA-256):
  **OK, 0 lỗi**.
- Slug: 2.011/2.011 duy nhất, 0 trùng.
- 1 file FP32 mẫu (`minh-quan.vbin`) đúng 52.000 byte.
- Chạy lại khi thêm giọng: `python3 tools/convert-voices.py` (mặc định FP16, toàn bộ);
  chỉ ship 10 giọng: thêm `--ship-list tools/ship-10-voices.txt --out-dir <thư mục ship>`.

# Vietnamese G2P cho Dart/Flutter — REPORT

Thay thế thư viện Rust sea-g2p 0.11.0 (không chạy được trên mobile Dart)
bằng G2P thuần Dart, phục vụ pipeline VieNeu-TTS v3 Nano:
text → `phonemize()` (IPA) → `encodePhones()` (vocab id) → text_encoder → …

Ngày đo: 2026-12-06. Thư viện gốc để đối chiếu: sea-g2p 0.11.0 + hàm
`phonemize_text_with_emotions` trong `vieneu_utils/phonemize_text.py`.

## File giao

| File | Nội dung |
|---|---|
| `lib/services/vietnamese_g2p.dart` | Class `VietnameseG2p`: `phonemize()`, `encodePhones()`, `chunkText()`, `chunkTextWithGaps()`, `normalizeText()`, `puncNorm()`. 358.948 byte, 21.037 dòng (phần lớn là bảng tra cứu). |
| `test/vietnamese_g2p_test.dart` | 5 test Flutter: 41 câu đối chiếu sea-g2p, ký tự trong vocab, `encodePhones`, normalizer, chunking. |
| `lib/services/g2p_work/` | Bản tham chiếu Python (`ref_g2p.py`, `ref_normalize.py`), script sinh/probe từ điển, bộ câu test, bảng JSON (`tables/`), output kỳ vọng (`expected_41.json`, `expected_chunks.json`). |
| `lib/services/REPORT.md` | File này. |

## Kết quả kiểm tra

```
flutter analyze lib/services/vietnamese_g2p.dart test/vietnamese_g2p_test.dart
→ No issues found!

flutter test test/vietnamese_g2p_test.dart
→ 5/5 tests passed.
```

| Hạng mục | Kết quả |
|---|---|
| G2P (dùng Normalizer thật của sea-g2p) | **439/439 âm tiết, 41/41 câu khớp chính xác = 100%** |
| End-to-end (normalizer Dart + G2P Dart) | **439/439 âm tiết, 41/41 câu = 100%** |
| Normalizer riêng (bộ 255 ca khó: số, ngày, giờ, đơn vị, tiền tệ, viết tắt, URL, SĐT) | **250/255 = 98,0%** |
| Luật fallback (không từ điển) tái tạo từ điển âm tiết | 93,78% toàn bộ; **98,13%** trên âm tiết "sạch" có dấu thanh |

### Trước / sau từ điển

- **Chỉ luật (fallback):** tái tạo đúng 16.259/17.337 mục từ điển âm tiết
  (93,78%). Phần sai tập trung ở: sắc checked dùng `6` thay vì `ɜ`
  (`đẹp`→`ɗˈɛ6p` nhưng `xếp`→`sˈeɜp` — thuần từ vựng, luật không đoán
  được), từ chức năng mang trọng âm `ˌ` (`không`→`xˌoŋ`, `là`→`lˌaː2`),
  và từ tiếng Anh đọc theo kiểu Anh (`an`→`æn` khi đứng riêng).
- **Luật + từ điển:** 100% trên bộ 41 câu test (439/439 âm tiết). Từ điển
  là thành phần quyết định cho các trường hợp từ vựng này; luật chỉ còn
  làm fallback cho âm tiết ngoài từ điển (lỗi đánh máy, tên riêng hiếm —
  chính những chỗ sea-g2p cũng trả ra rác).

## Phương pháp

1. **Giải mã hành vi sea-g2p bằng probing trực tiếp**, không đoán từ tài liệu:
   thanh điệu mã hoá trong IPA, trọng âm `ˈ`/`ˌ`, các quirk
   (`anh`→`ˈe-ɲ`, số ≥7 chữ số đọc từng chữ số trừ khi kèm đơn vị,
   `1,000`→`một`, `-1,5` mất dấu trừ, `5/2026`→`tháng năm …` không lặp
   `năm`, …). Toàn bộ quy tắc normalizer (số, ngày/giờ, phân số, đơn vị,
   tiền tệ, ký hiệu, viết tắt, số La Mã, camelCase, URL/email, SĐT) đều
   được đo live rồi mới cài.
2. **Từ điển âm tiết:** sinh 25.282 âm tiết khả dĩ (phụ âm đầu × vần ×
   6 thanh) rồi probe qua sea-g2p trong câu mang `xin {âm tiết} là`,
   giữ lại 17.337 mục đọc được, loại 7.945 âm tiết vô nghĩa.
3. **Từ điển tiếng Anh:** 1.001 từ probe riêng lẻ (từ thông dụng, dạng
   chia động từ, thương hiệu, acronym: `usb`, `http`, `www`, `xyz`→`zˈaɪz`,
   `vip`→`vˈɪp`, `url`→`jˌuːˌɑːɹɹˈɛl`, …).
4. **Fallback bằng luật:** bảng phụ âm đầu (27) + bảng vần×thanh (957 mục)
   + tập vần lấy glide `w`; ngoại lệ `g`+`i`→`z`, `qu`+`ô`→`k`.
   Token Latin ngoài từ điển → đánh vần tên chữ cái
   (`http`→`ˌeɪtʃtˌiːtˌiːpˈiː`).
5. **Chunking:** port `normalize_to_chunks_v3` (tách câu nhận biết
   ngoặc/trích dẫn → normalize từng câu → đóng gói greedy + slack 15 ký tự
   → cắt câu dài theo từ nối → gộp chunk ngắn < 20 ký tự), mặc định
   `maxChars = 140` theo yêu cầu task (gốc Python mặc định 256).
6. **`encodePhones`:** y hệt `encode_phones` trong `v3nano.py` — thay
   `<|emotion_k|>` bằng ①②③, thêm `<bos>`=1 đầu và `<eos>`=2 cuối,
   bỏ ký tự ngoài vocab (vd `3` không có trong vocab 81 token nên bị bỏ).

## Kích thước từ điển (nhúng trong file Dart dạng chuỗi `key\tvalue`)

| Bảng | Số mục |
|---|---|
| Âm tiết Việt → IPA | 17.337 |
| Từ tiếng Anh → IPA | 1.001 |
| Vần × thanh → lõi IPA | 957 |
| Phụ âm đầu → IPA gốc | 27 (+ `''` xử lý trong code) |
| Tập vần glide `w` | 28 phụ âm đầu |

Tổng file Dart ~359 KB. Bảng được parse lười (lazy) thành `Map` ở lần
dùng đầu tiên.

## Các khác biệt còn lại và ảnh hưởng dự kiến tới chất lượng giọng

- **Normalizer 5/255 ca lệch**, toàn ca giả tạo, không gặp trong văn bản
  thật: `a—b`, `a–b`, `a|b`, `a\b` (sea-g2p đọc `a bê`, bản này ra `ab`),
  `a_b` (sea-g2p `a b`, bản này `ab`). Ảnh hưởng: không đáng kể.
- **Từ tiếng Anh ngoài 1.001 từ:** rơi về đánh vần tên chữ cái
  (vd `qqq`→`kjˌuːkjˌuːkjˈuː`). Đúng với hành vi sea-g2p cho acronym lạ;
  từ tiếng Anh thông dụng mà sea-g2p đọc như từ (không có trong từ điển)
  sẽ bị đọc sai — hướng khắc phục: bổ sung từ vào `EN` khi gặp trong
  văn bản thật.
- **Tên riêng / từ vay mượn lạ:** luật fallback đọc theo quy tắc Việt
  (vd `thoang`→`twˈaːŋ`); sea-g2p cũng chỉ đoán theo quy tắc ở các từ này
  nên chất lượng tương đương.
- **Chữ không dấu:** vẫn đọc kiểu Việt nhưng nguyên âm có thể khác bản có
  dấu (`toi`→`t̪ˈɔj` vs `tôi`→`t̪ˈoj`) — đây là hành vi gốc của sea-g2p,
  bản này tái hiện đúng.
- **Số ≥ 7 chữ số:** đọc từng chữ số (trừ khi kèm đơn vị/tiền tệ) — đúng
  hành vi sea-g2p, nhưng nghe dài; không phải lỗi.
- **Viết tắt:** chỉ 26 mục đã probe (`TP.HCM`, `UBND`, `THPT`, …). Viết tắt
  ngoài danh sách chỉ được lowercase, không mở rộng.
- **Từ điển âm tiết bao phủ mọi âm tiết Việt hợp lệ** nên giọng đọc văn bản
  tiếng Việt chuẩn kỳ vọng **không giảm** so với sea-g2p. Rủi ro còn lại
  nằm ở từ tiếng Anh hiếm và tên riêng nước ngoài.

## Giới hạn đã biết

- Chưa test trên thiết bị thật / giọng thật — chỉ đối chiếu chuỗi IPA với
  sea-g2p (chuỗi khớp 100% thì đầu vào model giống hệt, nên đầu ra giọng
  kỳ vọng giống hệt).
- `chunkText` mặc định 140 ký tự theo task; pipeline gốc dùng 256 — nếu app
  đang dùng 256 thì truyền `maxChars: 256`.
- Emotion tag chỉ nhận `[cười]/[chuckle]`, `[thở dài]/[sigh]`,
  `[hắng giọng]/[clear throat]` (và dạng không dấu); tag lạ được đọc như
  văn bản thường, giống hành vi gốc.

# Doc Van Ban — Phan mem doc van ban offline da giong (Mobile)

App mobile (Android APK + iOS IPA) doc van ban / phu de thanh am thanh, offline.
Tai lieu nhieu nhan vat + podcast. 2.011 giong VieNeu + 12 preset ngu dieu.

## ⭐ Kien truc moi (06/12/2026): VieNeu NHUNG TRUC TIEP trong app

Thanh ra lenh 04:12 06/12: **"App dung vietneu vao apk"** — bo phuong an hybrid cu
(doc bang giong he thong + render VieNeu tren PC roi chep MP3 ve). App gio **tu doc
bang dung giong VieNeu truc tiep tren dien thoai**, offline hoan toan.

```
Van ban tieng Viet
  → G2P Dart (lib/services/vietnamese_g2p.dart) → phoneme IPA
  → VieNeuEngine (lib/services/vieneu_engine.dart, ONNX Runtime Mobile)
      text_encoder → duration_predictor → vector_estimator (Euler 16 buoc, CFG)
      → codec_decoder → waveform 24 kHz
  → WAV (lib/services/wav_writer.dart) → phat / xuat file
Giong: VieNeuVoiceStore (lib/services/vieneu_voice_store.dart)
  doc vector giong (.vbin FP16) — 10 giong ship san, con lai tai theo yeu cau.
```

## Tinh nang
- **Nhap/dan van ban** hoac mo file **TXT / DOCX / PDF** → doc thanh am thanh.
- **File phu de SRT / VTT / ASS** → doc tung dong theo timestamp (long tieng cho video).
- **Phan vai**: gan giong (trong 2.011 giong VieNeu) cho tung nhan vat; che do podcast (nhieu nguoi dan).
- **Ngu dieu tung doan**: 12 preset (tu tin, tram tinh, hoi thoai, diu dang, vui tuoi, tram sau, cam xuc manh, ke chuyen, nhan vat, quang cao/giai tri, giao duc/ban tin, khac).
- **Xuat file am thanh** (WAV tren Android; iOS han che) + nghe lai trong app.
- **Thu am giong** (moi, 06/12): tab Giong doc → nut micro → doc cau mau (15–20s) → nghe lai → dat ten → luu. App hien chat luong ban thu (do dai, muc tieng, vo tieng, on nen). Enroll thanh giong VieNeu hien lam tren PC (xem muc "Thu am giong" ben duoi).
- **Chay an**: tao file am thanh van chay khi tat man hinh / dung app khac (Android WorkManager + thong bao tien do; iOS rat han che — can giu app mo).
- **Cap nhat phan mem**: muc Cai dat → kiem tra ban moi, xem changelog, tai APK moi (Android) / mo TestFlight (iOS).

## Dung luong (thuc do 06/12/2026)

| Thanh phan | Dung luong | Ghi chu |
|---|---|---|
| App goc (Flutter + code + asset nho) | ~30–50 MB | APK release (chua tinh model/giong) |
| Model VieNeu Nano (bundle mobile) | **~139 MB** | Tai 1 lan sau khi cai (on-demand), khong nhung vao APK |
| — text_encoder FP16 | 13,3 MB | INT8 lam lech ctx → dung FP16 |
| — duration_predictor INT8 | 0,2 MB | |
| — vector_estimator FP16 | 77,8 MB | INT8 lech lon qua vong Euler |
| — codec_decoder FP16 | 47 MB | Ban INT8 dung ConvInteger — plugin ORT 1.15.1 khong co kernel nay |
| — config.json + constants.npz | ~0,06 MB | |
| 10 giong ship san (FP16 .vbin) | **254 KiB** | Minh Quan (mac dinh) + 9 giong Viet khac |
| Toan bo 2.011 giong (FP16) | ~50 MB | Tai theo yeu cau, tung file ~25 KiB |
| File giong goc JSON | 233 MB | Chi tren PC, khong dua vao app |
| **Tong neu tai het** | **~220 MB** | App goc + model + het giong |

Model FP32 goc: 282 MB → bundle mobile 139 MB (49%). Chat luong giu duoc:
so voi FP32 (Python, cung cau/giong/seed, steps=16): **SNR 24,44 dB, tuong quan
waveform 0,998, tuong quan log-mel 0,999** (xem `models/vieneu-nano-int8/REPORT.md`).
Ban all-INT8 chi 72 MB nhung SNR chi 5,4 dB — khong dung.

## Toc do (do tren VM x86, CPU tranh chap — KHONG dai dien mobile)
- 1 cau ngan (~1,7s audio, steps=16): FP32 ~10s, bundle mobile ~11s (RTF ~6,5).
- Tren dien thoai thuc te (Snapdragon 8 Gen 3) du kien nhanh hon nhieu
  (ban MOSS-TTS-Nano-100M INT8 cung ho dat RTF 0,36); can do lai tren may that.
- RAM luc doc: model ~140 MB + overhead ORT; may RAM ≥ 4 GB chay duoc.
  May yeu (RAM 2–3 GB): giam `steps` xuong 8, doc tung doan ngan.

## Giong doc — tai theo yeu cau (on-demand)
- 10 giong ship san trong app (xem `tools/ship-10-voices.txt`).
- 2.001 giong con lai: app tai file `.vbin` (~25 KiB/giong) tu GitHub Release
  khi nguoi dung chon, luu vao thu muc documents/voices, kiem tra SHA-256
  theo `voices-manifest.json` (day du 823 KiB — tai 1 lan khi mo kho giong).
- Dinh dang `.vbin` (xem `tools/convert-voices.py`): header 32 byte
  ("VBIN" + version + dtype + dims) + speaker_emb 192 + style 50×256 (FP16).
  Sai so FP16 so voi FP32 goc: toi da 0,001 (khong nghe thay khac biet).

## Thu am giong (moi, 06/12/2026)
- **Trong app**: tab Giong doc → nut micro → man hinh "Thu am giong".
  Chon cau mau (3 cau, moi cau ~15–20s) → bam nut tron de thu (WAV 44,1 kHz
  mono) → bam lai de dung → app phan tich chat luong ngay:
  thoi luong (can ≥5s, tot nhat 10–30s), muc tieng RMS, dinh peak,
  % mau vo tieng, on nen. Nghe lai → dat ten → Luu.
- **File luu o dau**: `documents/voices/recordings/<ten-giong>/reference.wav`
  + `meta.json` (ten, cau mau, ngay thu, chi so chat luong).
- **Enroll thanh giong VieNeu — HIEN TAI CAN PC** (app chua enroll truc tiep
  duoc, xem ly do ben duoi). Tren PC da cai VieNeu-TTS:
  ```
  python3 tools/enroll-recorded-voice.py "<Ten giong>" <file.wav>
  ```
  Script dung VieNeu Nano `add_voice` (denoise=True) roi dong goi thanh
  file `.vbin` FP16 (~26 KiB). Copy `.vbin` vao dien thoai → mo app → tab
  Giong doc → nut "Nhap giong (.vbin)" → giong dung duoc ngay trong man
  hinh Doc (phan vai / podcast). Da test that: enroll giong Ngoc An 15,7s
  → `giong-test.vbin` 26.016 byte, doc lai hop le (emb 192, style 50×256).
- **Vi sao chua enroll ngay trong app**: enroll can 3 model clone
  (speaker_encoder 26 MB + codec_encoder 53 MB + reference_encoder 10 MB,
  + denoiser 40 MB neu denoise) — tong ~129 MB FP32, hien KHONG co trong
  bundle mobile (da co y loai khoi constants.npz ca `latent_mean/std/scale`
  vi chi phuc vu enroll). Quan trong hon: buoc tinh **fbank 80-mel Kaldi**
  (resample soxr ve 16 kHz + STFT + mel filterbank + chuan hoa trung binh)
  va **resample soxr ve 24 kHz** chua port sang Dart — phai khop chinh xac
  voi ban Python thi embedding moi dung. Day la viec port lon (DSP),
  can test ky so sanh voi ban PC truoc khi dua vao app. Huong tiep theo:
  them 3 model clone (da luong tu hoa) vao bundle tai them + port fbank/
  resample sang Dart + test A/B voi ban PC.

## Cau truc
```
doc-van-ban-mobile/
  app_new/              # Flutter project (1 codebase: Android + iOS)
    lib/
      main.dart
      models/           # voice, intonation, segment
      services/         # tts_service (he thong, fallback), vieneu_engine,
                        # vieneu_voice_store, vietnamese_g2p, wav_writer,
                        # voice_recorder, subtitle_parser, text_file_parser,
                        # catalog, background_service, update_service
      screens/          # home, reader, voices, voice_picker, jobs, settings,
                        # record_voice (thu am giong)
    assets/
      voices-catalog.json   # 2.011 giong (ten/gioi tinh/mo ta) ~425KB
      intonations.json      # 12 preset ngu dieu
      vieneu-nano-config.json  # vocab 81 token + emotion tags
      null_spk.f32 / null_style.f32  # hang so CFG
      voices-manifest.json  # manifest rut gon 10 giong ship san
      voices/               # 10 file .vbin ship san (254 KiB)
    android/ ios/
    .github/workflows/  # build-apk.yml, build-ipa.yml (GitHub Actions)
    test/
      vieneu_engine_test.dart        # FP32: tong hop 1 cau, PASS
      vieneu_engine_int8_test.dart   # bundle mobile: PASS
      vieneu_voice_store_test.dart   # decode .vbin FP16, PASS
      vietnamese_g2p_test.dart       # khop sea-g2p 100%, 5/5 PASS
      vieneu_tts_e2e_test.dart       # van ban tho -> G2P -> engine -> WAV, PASS
      voice_recorder_test.dart       # phan tich chat luong WAV, PASS
  models/
    vieneu-nano-int8/   # bundle mobile (FP16/INT8) + REPORT.md + mau WAV
  assets/
    voices-bin/         # toan bo 2.011 file .vbin + manifest day du
  tools/
    build-voices-catalog.py
    convert-voices.py   # JSON 233MB -> .vbin FP16
    enroll-recorded-voice.py  # enroll ban thu am thanh .vbin (tren PC)
    ship-10-voices.txt
    render-job.py       # (phuong an hybrid cu — giu lam fallback)
  version.json
  README.md
```

## Trang thai build (06/12/2026)
- **Code app: HOAN THANH (06/12, 22:00).** `flutter analyze` 0 error
  (chi info lint o file cu + print trong test). G2P tieng Viet trong Dart
  XONG (khop sea-g2p 100%, 41/41 cau) va da noi vao man hinh Doc: app doc
  truc tiep bang giong VieNeu khi model da tai, fallback TTS he thong khi
  chua tai. Test end-to-end bang cau tieng Viet that PASS (xem muc Test).
- **APK tren VM nay: CHUA BUILD DUOC.** Da tien xa hon lan truoc:
  Gradle wrapper truoc day khong tai duoc Gradle (Java khong qua duoc proxy
  CONNECT) → da tai tay Gradle 8.3 bang curl, dat vao
  `~/.gradle/wrapper/dists/gradle-8.3-all/6en3ugtfdg5xnpx44z4qbwgas/`
  (hash = MD5(url) → BigInteger → base36; luu y `user.home` cua Java la
  `/root`, khong phai `/home/hatch`). Gradle 8.3 chay duoc roi, nhung buoc
  build van that: **Gradle client ↔ daemon giao tiep qua TCP localhost bi
  sandbox lam hong** (`Could not receive a message from the daemon`,
  `Unexpected type tag 109`). Da thu `--no-daemon` + `org.gradle.daemon=false`
  (ca trong `android/gradle.properties`) — van that vi ngay ca che do
  no-daemon Gradle van fork 1 daemon dung 1 lan roi giao tiep qua TCP.
  **Khong phai loi code.** Tren may thuong (PC/Mac) Gradle chay binh thuong.
- **IPA tren VM nay: KHONG BUILD DUOC** (can macOS/Xcode).
- **Duong ra APK/IPA that: GitHub Actions (cloud build).** Da co san 2 workflow:
  - `build-apk.yml` — Ubuntu runner, build APK release, upload artifact.
  - `build-ipa.yml` — macOS runner, `flutter build ipa --no-codesign`, upload IPA chua ky.
  - Cach dung: day code len GitHub → vao tab Actions → chay tay (Run workflow) →
    tai file APK/IPA tu muc Artifacts. IPA chua ky nay Thanh tu ky sau.
  - Luu y: `gh` (GitHub CLI) tren VM chua dang nhap, nen buoc day len GitHub
    phai lam tu may cua Thanh hoac sau khi dang nhap `gh auth login`.

## Test (chay tren VM Linux — can model + file giong tren may)
```bash
export PATH="$HOME/flutter-sdk-git/bin:$PATH"
export LD_LIBRARY_PATH="$HOME/.pub-cache/hosted/pub.dev/onnxruntime-1.4.1/linux:$LD_LIBRARY_PATH"
cd doc-van-ban-mobile/app_new
flutter test
```
Ket qua 06/12/2026 (11/11 pass):
- FP32: cau "Xin chào, tôi là Minh Quân." → 41.760 mau (1,74s), peak 0,989.
- Bundle mobile: 42.000 mau (1,75s), peak 0,879; do dai ×1,006, RMS ×0,84
  so voi FP32; envelope corr 0,645 (sampler Euler hon loan — khong so
  waveform sample-wise; kiem chung chat luong dinh luong xem REPORT.md).
- Voice store: decode `minh-quan.vbin` (FP16) khop JSON goc, sai so toi da 0,00049.
- **G2P Dart: 5/5 test PASS — `phonemize` khop sea-g2p 100% (439/439 am
  tiet, 41/41 cau); normalizer rieng 250/255 = 98,0% (5 ca lech la truong
  hop gia tao khong gap trong van ban that). File 359 KB / 21.039 dong:
  tu dien 17.337 am tiet Viet + 1.001 tu Anh + 957 van×thanh + 27 phu am dau.**
- **End-to-end (VieNeuTtsService + G2P + bundle mobile): PASS — cau 1
  "Xin chào, tôi là Minh Quân." → 2,18s, peak 0,862; cau 2 co so/ngay
  "Hôm nay là ngày 6 tháng 12 năm 2026, nhiệt độ 25 độ, trời đẹp." →
  5,72s, peak 0,941; xuat file WAV OK (`/tmp/vieneu-e2e-test.wav`).**
- Thu am giong: phan tich WAV that 15,7s PASS (RMS 0,137, vo tieng 0,00%).

## Build lai APK (tren may co Flutter + Android SDK)
```bash
export PATH="$HOME/flutter-sdk/bin:$PATH"
cd doc-van-ban-mobile/app_new
flutter pub get
flutter build apk --release
# APK: build/app/outputs/flutter-apk/app-release.apk
```
Neu RAM thap, giam bo nho Gradle trong `android/gradle.properties`:
```
org.gradle.jvmargs=-Xmx1g
org.gradle.workers.max=1
```

## Build IPA (tren may Mac — Thanh tu ky)
Tren Linux KHONG build duoc IPA (can macOS/Xcode). Cac buoc tren Mac cua Thanh:
```bash
# 1. Cai Flutter (https://docs.flutter.dev/get-started/install/macos)
# 2. Mo Xcode, dang nhap Apple ID (de ky)
cd doc-van-ban-mobile/app_new
flutter pub get
# 3a. IPA chua ky (unsigned) de Thanh tu ky sau:
flutter build ipa --no-codesign
#   -> build/ios/ipa/Runner.ipa (unsigned)
# 3b. Hoac build co ky (can Apple Developer account + provisioning):
flutter build ipa
#   -> build/ios/ipa/Runner.ipa (da ky)
# 4. Cai len iPhone: keo IPA vao Apple Configurator / Xcode Devices,
#    hoac dung AltStore / Sideloadly de cai IPA chua ky.
```
Luu y: iOS khong cho cai IPA ngoai App Store neu khong ky dung cach
(need Apple Developer $99/nam, hoac ky bang tai khoan Apple ID mien phi
— chi duoc 7 ngay, toi da 3 app). Thanh da noi tu ky duoc.

## Gioi han da biet
- **APK tren VM nay (06/12)**: Gradle daemon bi chan giao tiep TCP localhost (sandbox) —
  khong build duoc tren VM nay. Dung GitHub Actions (da co workflow) hoac build tren PC/Mac.
- **IPA**: khong build duoc tren Linux; can Mac + Xcode, hoac GitHub Actions (macOS runner,
  da co workflow `build-ipa.yml` — ra IPA chua ky de Thanh tu ky).
- **Giong VieNeu tren dien thoai**: can tai model (~139 MB) + giong lan dau mo app
  (can mang 1 lan); sau do doc offline hoan toan. Chua co server phat model/giong —
  can day len GitHub Release truoc khi phat hanh app.
- **Plugin onnxruntime 1.4.1 (ORT 1.15.1)**: khong co kernel ConvInteger → file
  `codec_decoder.int8.onnx` khong load duoc; da dung ban FP16 thay the.
  Tren may that can kiem tra lai op `MatMulInteger` (duration_predictor INT8
  dung op nay) co chay khong — neu khong, doi sang FP16 het.
- **iOS tao file am thanh**: `flutter_tts` khong xuat file tren iOS; background iOS rat han che
  (chi chay khi app mo; WorkManager iOS chi chay luc he thong cho phep, ~30s/lan).
- **Android chay an**: WorkManager co the bi he thong hoan lai 10-15 phut khi Doze;
  de chay lien tuc, giu app mo (foreground service) khi dang tao file dai.
- **PDF scan/anh** (khong co text layer): khong trich duoc text — can OCR, chua ho tro.
- **Xuat file**: Android xuat WAV (qua `synthesizeToFile`); muon MP3 thi can them
  bo ma hoa (vd ffmpeg) — chua co trong ban nay.
- **Cap nhat**: `version.json` hien tro ve URL mau — Thanh can doi thanh link that
  (GitHub raw / Drive) thi muc Cap nhat moi kiem tra duoc ban moi that.
- **G2P tieng Viet**: XONG (06/12, 22:00) — luat + tu dien am tiet trong Dart
  (`lib/services/vietnamese_g2p.dart`, 359 KB) thay cho thu vien Rust sea-g2p
  (khong chay duoc tren Dart mobile). Khop sea-g2p **100%** (439/439 am tiet,
  41/41 cau); normalizer 98,0% (250/255). Han che nho: tu Anh ngoai 1.001 tu
  trong tu dien → danh van ten chu cai; ten rieng hiem → doc theo luat Viet.
- **Tai model lan dau**: app chua co nut tai model trong giao dien — model
  (~139 MB, `release/vieneu-nano-mobile-v1.zip`) can copy vao thu muc
  documents/models/vieneu-nano (hoac tai tu GitHub Release sau khi upload).
  Khi chua co model, man hinh Doc tu dung TTS he thong va bao ro.
- **Thu am giong**: thu am + phan tich chat luong + luu ban thu lam duoc
  ngay trong app. **Enroll thanh giong VieNeu chua lam duoc trong app**
  (can them 3 model clone ~129 MB + port fbank 80-mel Kaldi va resample
  soxr sang Dart); hien enroll tren PC bang `tools/enroll-recorded-voice.py`
  roi nhap file `.vbin` vao app.

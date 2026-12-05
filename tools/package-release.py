#!/usr/bin/env python3
"""Dong goi model + giong VieNeu de upload len GitHub Release.

App tai on-demand sau khi cai:
  - Model bundle (~139 MB): 1 file zip, tai 1 lan.
  - Giong: tung file .vbin (~25 KiB/giong), tai khi nguoi dung chon.
    (GitHub Release chua tung file rieng; app kiem SHA-256 theo manifest.)

Chay: python3 tools/package-release.py
Ra: release/vieneu-nano-mobile-v1.zip  +  release/voices-manifest.json
     (file .vbin rieng le giu nguyen tai assets/voices-bin/)
"""
import json
import os
import shutil
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODEL_DIR = os.path.join(ROOT, "models", "vieneu-nano-int8")
VOICES_DIR = os.path.join(ROOT, "assets", "voices-bin")
OUT_DIR = os.path.join(ROOT, "release")

# Bundle chinh ship cho app Flutter (xem models/vieneu-nano-int8/REPORT.md).
SHIPPED_MODELS = [
    "text_encoder.fp16.onnx",
    "duration_predictor.int8.onnx",
    "vector_estimator.fp16.onnx",
    "codec_decoder.fp16.onnx",  # FP16 vi INT8 dung ConvInteger (ORT 1.15.1 khong co)
    "config.json",
    "constants.npz",
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)

    # 1. Model bundle zip.
    model_zip = os.path.join(OUT_DIR, "vieneu-nano-mobile-v1.zip")
    total = 0
    with zipfile.ZipFile(model_zip, "w", zipfile.ZIP_DEFLATED) as z:
        for name in SHIPPED_MODELS:
            p = os.path.join(MODEL_DIR, name)
            if not os.path.exists(p):
                print(f"THIEU: {p}")
                continue
            z.write(p, arcname=name)
            total += os.path.getsize(p)
            print(f"  + {name} ({os.path.getsize(p) // 1024} KiB)")
    print(f"Model zip: {model_zip} ({os.path.getsize(model_zip) // 1024 // 1024} MB, "
          f"goc {total // 1024 // 1024} MB)")

    # 2. Manifest day du (de app biet URL + SHA-256 tung giong).
    src_manifest = os.path.join(VOICES_DIR, "voices-manifest.json")
    dst_manifest = os.path.join(OUT_DIR, "voices-manifest.json")
    shutil.copy(src_manifest, dst_manifest)
    m = json.load(open(dst_manifest))
    print(f"Manifest: {len(m['voices'])} giong, default={m['default_voice']}")

    # 3. Kiem dem file .vbin.
    vbins = [f for f in os.listdir(VOICES_DIR) if f.endswith(".vbin")]
    print(f"File .vbin san sang upload rieng le: {len(vbins)} "
          f"({sum(os.path.getsize(os.path.join(VOICES_DIR, f)) for f in vbins) // 1024 // 1024} MB)")

    print()
    print("Upload len GitHub Release (tag vd 'voices-v1'):")
    print(f"  - {model_zip}")
    print(f"  - {dst_manifest}")
    print(f"  - {len(vbins)} file .vbin trong {VOICES_DIR}/ (co the upload theo lo)")
    print("URL mau (thay <repo> bang repo that):")
    print("  https://github.com/<user>/<repo>/releases/download/voices-v1/vieneu-nano-mobile-v1.zip")
    print("  https://github.com/<user>/<repo>/releases/download/voices-v1/<slug>.vbin")


if __name__ == "__main__":
    main()

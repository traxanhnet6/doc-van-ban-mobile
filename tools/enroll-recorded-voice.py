#!/usr/bin/env python3
"""Enroll 1 giong thu am tren dien thoai thanh file .vbin cho app mobile.

Luong lam viec:
  1. Tren dien thoai: man hinh "Thu am giong" -> thu am -> luu
     (file reference.wav trong documents/voices/recordings/<slug>/).
  2. Copy file reference.wav sang PC nay.
  3. Chay script nay (can venv VieNeu da cai):
         python3 tools/enroll-recorded-voice.py "<Ten giong>" <file.wav>
     Script dung VieNeu Nano add_voice (denoise=True) de enroll,
     roi dong goi preset thanh .vbin (dinh dang vbin-1, FP16).
  4. Copy file .vbin ra duoc vao dien thoai, mo app -> tab Giong doc
     -> nut "Nhap giong (.vbin)" de them vao danh sach giong.
     Sau do giong dung duoc ngay trong man hinh Doc (phan vai / podcast).

Yeu cau:
  - Venv VieNeu: ~/workspace/vieneu-venv (hoac dat VIENEU_VENV).
  - File WAV: mono/stereo deu duoc, toi thieu 5 giay (khuyen 10-30s),
    doc o cho yen tinh, khong vo tieng.
"""

import argparse
import os
import re
import struct
import sys
import unicodedata

import numpy as np

MAGIC = b"VBIN"
VERSION = 1
HEADER = struct.Struct("<4sHHIII12s")  # 32 byte
DTYPE_CODE = {"fp16": 0, "fp32": 1}


def slugify(name: str) -> str:
    """Giong slug cua tools/convert-voices.py (NFKD + bo combining).

    Luu y: 'd' co dau (d) BI LOAI BO (vi D khong phan tach duoc),
    nen "Duc Tri" -> "uc-tri". Giua nguyen de file .vbin khop voi
    quy tac dat ten cua manifest goc.
    """
    s = unicodedata.normalize("NFKD", name)
    s = "".join(c for c in s if not unicodedata.combining(c))
    s = s.lower()
    s = re.sub(r"[^a-z0-9]+", "-", s)
    s = re.sub(r"-+", "-", s).strip("-")
    return s or "voice"


def pack_voice(emb: np.ndarray, style: np.ndarray, dtype: str = "fp16") -> bytes:
    dt = np.float16 if dtype == "fp16" else np.float32
    emb = np.asarray(emb, dtype=np.float32).reshape(-1)
    style = np.asarray(style, dtype=np.float32).reshape(-1)
    header = HEADER.pack(MAGIC, VERSION, DTYPE_CODE[dtype],
                         int(emb.shape[0]), 50, 256, b"\x00" * 12)
    return header + emb.astype(dt).tobytes() + style.astype(dt).tobytes()


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Enroll giong thu am thanh file .vbin cho app mobile.")
    ap.add_argument("name", help="Ten giong (vd: 'Giong Me')")
    ap.add_argument("wav", help="Duong dan file WAV thu am (reference.wav)")
    ap.add_argument("--gender", default="", choices=["", "nam", "nu"],
                    help="Gioi tinh cua giong (ghi vao metadata)")
    ap.add_argument("--desc", default="",
                    help="Mo ta ngan ve giong")
    ap.add_argument("--out-dir", default=".",
                    help="Thu muc ghi file .vbin (mac dinh: thu muc hien tai)")
    ap.add_argument("--dtype", default="fp16", choices=["fp16", "fp32"],
                    help="Dinh dang so trong .vbin (mac dinh: fp16)")
    ap.add_argument("--no-denoise", action="store_true",
                    help="Khong dung denoiser (mac dinh: co denoise)")
    args = ap.parse_args()

    if not os.path.isfile(args.wav):
        print(f"KHONG TIM THAY FILE: {args.wav}", file=sys.stderr)
        return 1

    venv = os.environ.get("VIENEU_VENV", os.path.expanduser(
        "~/workspace/vieneu-venv"))
    venv_py = os.path.join(venv, "bin", "python")
    if os.path.exists(venv_py) and sys.executable != venv_py:
        # Chay lai trong venv de co san module vieneu.
        os.execv(venv_py, [venv_py, os.path.abspath(__file__)] + sys.argv[1:])

    from vieneu import Vieneu

    print(f"Enroll giong '{args.name}' tu {args.wav} ...")
    tts = Vieneu(mode="v3nano", threads=2)
    tts.add_voice(args.name, args.wav, denoise=not args.no_denoise,
                  description=args.desc, gender=args.gender, save=False)
    preset = tts._preset_voices[args.name]
    emb = np.asarray(preset["speaker_emb"], dtype=np.float32)
    style = np.asarray(preset["style"], dtype=np.float32)
    print(f"  speaker_emb: {emb.shape}, style: {style.shape}")

    blob = pack_voice(emb, style, args.dtype)
    slug = slugify(args.name)
    out_path = os.path.join(args.out_dir, f"{slug}.vbin")
    os.makedirs(args.out_dir, exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(blob)
    print(f"DA GHI: {out_path} ({len(blob)} byte, {args.dtype})")
    print()
    print("Buoc tiep theo:")
    print("  1. Copy file .vbin vao dien thoai.")
    print("  2. Mo app -> tab Giong doc -> nut 'Nhap giong (.vbin)'.")
    print("  3. Giong dung duoc ngay trong man hinh Doc (phan vai / podcast).")
    return 0


if __name__ == "__main__":
    sys.exit(main())

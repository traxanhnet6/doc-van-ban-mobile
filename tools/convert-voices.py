#!/usr/bin/env python3
"""Chuyen file giong VieNeu-TTS v3 Nano dang JSON (233MB) sang binary gon nhe (.vbin).

Moi giong -> 1 file .vbin rieng de app mobile tai theo yeu cau (on-demand):
    speaker_emb [192] + style [50, 256], luu FP16 (mac dinh) hoac FP32.

Dinh dang .vbin (little-endian):
    Header 32 byte:
        0..3   magic  b"VBIN"
        4..5   version uint16 (=1)
        6..7   dtype_code uint16 (0 = float16, 1 = float32)
        8..11  emb_len uint32 (=192)
        12..15 style_rows uint32 (=50)
        16..19 style_cols uint32 (=256)
        20..31 reserved (0)
    Payload: speaker_emb (emb_len so) roi style (rows*cols so), cung dtype.

    Kich thuoc / giong: FP16 = 32 + (192 + 50*256)*2 = 26.016 byte
                        FP32 = 32 + (192 + 50*256)*4 = 52.000 byte

Tai sao FP16 duoc (do tren 61 giong mau ngau nhien, xem REPORT.md):
    speaker_emb: sai so tuyet doi toi da <= 0,001 (trung binh ~0,00013),
                 trong khi |gia tri| trung vi ~0,62 (p99 ~2,58) -> sai so tuong doi ~0,1%.
    style:       sai so toi da <= 0,0005 (trung binh ~0,00001).
    Engine suy luan (vieneu/v3nano.py: infer) tu upcast ve float32
    (np.asarray(..., dtype=np.float32)) nen FP16 luu tru trong suot voi engine.

Su dung:
    python3 convert-voices.py [--src ...] [--out-dir ...] [--dtype fp16|fp32]
                              [--only ten1,ten2,... | --ship-list file.txt]
                              [--check-fp16 N] [--verify]
    --check-fp16 N : chi do sai so FP16 tren N giong mau, khong ghi file.
    --verify       : doc lai toan bo .vbin, doi chieu voi JSON goc + kiem tra sha256.
    --only         : chi chuyen cac giong co ten chinh xac trong danh sach.
    --ship-list    : file text, moi dong 1 ten giong (dung cho bo ship san trong app).

Manifest: voices-manifest.json trong out-dir, moi muc:
    {name, gender, description, file, size, sha256, dtype,
     speaker_emb_len, style_shape}
"""
import argparse
import hashlib
import json
import os
import re
import struct
import sys
import unicodedata

import numpy as np

SRC_DEFAULT = "/home/hatch/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json"
OUT_DEFAULT = "/home/hatch/workspace/doc-van-ban-mobile/assets/voices-bin"

MAGIC = b"VBIN"
VERSION = 1
HEADER = struct.Struct("<4sHHIII12s")  # 32 byte
assert HEADER.size == 32

DTYPE_CODE = {"fp16": 0, "fp32": 1}
CODE_DTYPE = {0: "fp16", 1: "fp32"}
NP_DTYPE = {"fp16": np.float16, "fp32": np.float32}


def slugify(name: str) -> str:
    """Slug hoa ten giong, kem 8 ky tu dau cua ID [..] de tranh trung ten.

    Vd: "Minh Quân" -> "minh-quan"
        "Aaditya - Healthcare Advisor [SVdvKlYuyNTd1xzQqLWD]" -> "aaditya-healthcare-advisor-svdvklyu"
    Da kiem tra: 2.011/2.011 slug duy nhat, 0 trung lap.
    """
    m = re.search(r"\[([A-Za-z0-9]+)\]", name)
    suffix = m.group(1)[:8].lower() if m else ""
    base = re.sub(r"\[.*?\]", "", name).strip()
    base = unicodedata.normalize("NFKD", base)
    base = "".join(c for c in base if not unicodedata.combining(c))
    base = base.lower()
    base = re.sub(r"[^a-z0-9]+", "-", base).strip("-")
    return f"{base}-{suffix}" if suffix else base


def pack_voice(emb: np.ndarray, style: np.ndarray, dtype: str) -> bytes:
    dt = NP_DTYPE[dtype]
    emb = np.asarray(emb, dtype=np.float32).reshape(-1)
    style = np.asarray(style, dtype=np.float32).reshape(-1)
    header = HEADER.pack(MAGIC, VERSION, DTYPE_CODE[dtype],
                         int(emb.shape[0]), 50, 256, b"\x00" * 12)
    return header + emb.astype(dt).tobytes() + style.astype(dt).tobytes()


def unpack_voice(blob: bytes):
    if len(blob) < HEADER.size or blob[:4] != MAGIC:
        raise ValueError("khong phai file .vbin (sai magic)")
    _, ver, code, emb_len, rows, cols, _ = HEADER.unpack(blob[:HEADER.size])
    dt = NP_DTYPE[CODE_DTYPE[code]]
    itemsize = np.dtype(dt).itemsize
    n_emb, n_sty = emb_len, rows * cols
    off = HEADER.size
    emb = np.frombuffer(blob, dtype=dt, count=n_emb, offset=off).astype(np.float32)
    sty = np.frombuffer(blob, dtype=dt, count=n_sty,
                        offset=off + n_emb * itemsize).astype(np.float32)
    return emb, sty.reshape(rows, cols), CODE_DTYPE[code]


def load_src(path: str):
    print(f"Doc {path} ...", flush=True)
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    return data


def check_fp16(presets, n: int, seed: int = 42):
    import random
    names = list(presets)
    random.seed(seed)
    sample = random.sample(names, min(n, len(names)))
    if "Minh Quân" in presets and "Minh Quân" not in sample:
        sample.append("Minh Quân")
    emb_max, sty_max, emb_mean, sty_mean = [], [], [], []
    for name in sample:
        e = np.array(presets[name]["speaker_emb"], dtype=np.float32)
        s = np.array(presets[name]["style"], dtype=np.float32)
        e16 = e.astype(np.float16).astype(np.float32)
        s16 = s.astype(np.float16).astype(np.float32)
        emb_max.append(float(np.abs(e - e16).max()))
        sty_max.append(float(np.abs(s - s16).max()))
        emb_mean.append(float(np.abs(e - e16).mean()))
        sty_mean.append(float(np.abs(s - s16).mean()))
    print(f"Mau FP16: n={len(sample)} giong")
    print(f"  speaker_emb: max abs err  min={min(emb_max):.6f} "
          f"median={float(np.median(emb_max)):.6f} max={max(emb_max):.6f}; "
          f"mean abs err (median)={float(np.median(emb_mean)):.6f}")
    print(f"  style:       max abs err  min={min(sty_max):.6f} "
          f"median={float(np.median(sty_max)):.6f} max={max(sty_max):.6f}; "
          f"mean abs err (median)={float(np.median(sty_mean)):.6f}")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--src", default=SRC_DEFAULT)
    ap.add_argument("--out-dir", default=OUT_DEFAULT)
    ap.add_argument("--dtype", choices=["fp16", "fp32"], default="fp16")
    ap.add_argument("--only", default="",
                    help="chi chuyen cac ten giong, cach nhau bang dau phay")
    ap.add_argument("--ship-list", default="",
                    help="file text, moi dong 1 ten giong can chuyen")
    ap.add_argument("--check-fp16", type=int, default=0,
                    help="chi do sai so FP16 tren N giong mau roi thoat")
    ap.add_argument("--verify", action="store_true",
                    help="doc lai .vbin, doi chieu JSON goc + sha256 manifest")
    args = ap.parse_args()

    data = load_src(args.src)
    presets = data["presets"]
    print(f"default_voice: {data.get('default_voice')}; "
          f"tong: {len(presets)} giong", flush=True)

    if args.check_fp16:
        check_fp16(presets, args.check_fp16)
        return 0

    wanted = None
    if args.only:
        wanted = {n.strip() for n in args.only.split(",") if n.strip()}
    elif args.ship_list:
        with open(args.ship_list, encoding="utf-8") as f:
            wanted = {ln.strip() for ln in f if ln.strip()}
    if wanted is not None:
        missing = wanted - set(presets)
        if missing:
            print(f"CANH BAO: khong tim thay {len(missing)} giong: "
                  f"{sorted(missing)[:5]}", file=sys.stderr)
        names = [n for n in presets if n in wanted]
    else:
        names = list(presets)
    print(f"Can chuyen: {len(names)} giong, dtype={args.dtype}", flush=True)

    os.makedirs(args.out_dir, exist_ok=True)
    manifest = {"format": "vbin-1", "dtype": args.dtype,
                "source": os.path.basename(args.src),
                "default_voice": data.get("default_voice"),
                "total": len(names), "voices": []}
    seen_slugs = set()
    for i, name in enumerate(names, 1):
        p = presets[name]
        emb = np.array(p["speaker_emb"], dtype=np.float32)
        sty = np.array(p["style"], dtype=np.float32)
        assert emb.shape == (192,), f"{name}: speaker_emb {emb.shape}"
        assert sty.shape == (50, 256), f"{name}: style {sty.shape}"
        slug = slugify(name)
        if slug in seen_slugs:
            raise SystemExit(f"TRUNG SLUG: {slug} ({name})")
        seen_slugs.add(slug)
        fname = f"{slug}.vbin"
        blob = pack_voice(emb, sty, args.dtype)
        fpath = os.path.join(args.out_dir, fname)
        with open(fpath, "wb") as f:
            f.write(blob)
        manifest["voices"].append({
            "name": name,
            "gender": p.get("gender"),
            "description": p.get("description", ""),
            "file": fname,
            "size": len(blob),
            "sha256": hashlib.sha256(blob).hexdigest(),
            "dtype": args.dtype,
            "speaker_emb_len": 192,
            "style_shape": [50, 256],
        })
        if i % 500 == 0 or i == len(names):
            print(f"  ... {i}/{len(names)}", flush=True)

    mpath = os.path.join(args.out_dir, "voices-manifest.json")
    with open(mpath, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, separators=(",", ":"))
    total = sum(v["size"] for v in manifest["voices"])
    print(f"Xong: {len(names)} file .vbin, tong {total} byte "
          f"({total/1048576:.1f} MiB); manifest: {mpath}")

    if args.verify:
        print("Verify: doc lai .vbin + doi chieu JSON goc ...", flush=True)
        bad = 0
        for v in manifest["voices"]:
            blob = open(os.path.join(args.out_dir, v["file"]), "rb").read()
            if hashlib.sha256(blob).hexdigest() != v["sha256"]:
                print("  SHA SAI:", v["file"]); bad += 1; continue
            emb, sty, dt = unpack_voice(blob)
            src = presets[v["name"]]
            e0 = np.array(src["speaker_emb"], dtype=np.float32)
            s0 = np.array(src["style"], dtype=np.float32)
            tol = 0.002 if dt == "fp16" else 0.0
            if (np.abs(emb - e0).max() > tol or
                    np.abs(sty - s0).max() > tol):
                print("  SAI SO VUOT:", v["file"]); bad += 1
        print("Verify:", "OK, 0 loi" if bad == 0 else f"{bad} LOI")
        return 1 if bad else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())

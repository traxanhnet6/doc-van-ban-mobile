#!/usr/bin/env python3
"""Ablation: which INT8 graph drives end-to-end drift? Same x0/T/FP32-ctx-ref.
Variants of (text, ve, dec); duration always FP32 here (shared T)."""
import json, math
from pathlib import Path
import numpy as np
import onnxruntime as ort
from scipy.signal import stft

FP32_DIR = Path("/home/hatch/workspace/.cache/huggingface/hub/models--pnnbao-ump--VieNeu-TTS-v3-Nano"
                "/snapshots/aba295eb96a6fa6003ebe417cc1f2802a7adc1dc")
D = Path(__file__).resolve().parent
VOICES = Path("/home/hatch/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json")
TEXT = "Xin chào các bạn, đây là bản thử nghiệm giọng nói tiếng Việt trên điện thoại di động."
SEED, STEPS, CFG, SR = 42, 16, 3.0, 24000

from vieneu_utils.phonemize_text import phonemize_text_with_emotions
from vieneu_utils.core_utils import trim_and_fade

def sess(p):
    so = ort.SessionOptions(); so.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
    so.log_severity_level = 3
    return ort.InferenceSession(str(p), so, providers=["CPUExecutionProvider"])

def mel_corr(a, b, sr=SR, n_fft=1024, hop=256, n_mels=80):
    def mel(wav):
        _, _, Z = stft(wav, fs=sr, window="hann", nperseg=n_fft, noverlap=n_fft - hop,
                       nfft=n_fft, boundary=None, padded=False)
        mag = np.abs(Z) ** 2
        hz2mel = lambda f: 2595 * np.log10(1 + f / 700)
        mel2hz = lambda m: 700 * (10 ** (m / 2595) - 1)
        pts = mel2hz(np.linspace(hz2mel(0), hz2mel(sr / 2), n_mels + 2))
        ff = np.linspace(0, sr / 2, n_fft // 2 + 1)
        fb = np.zeros((n_mels, n_fft // 2 + 1))
        for m in range(1, n_mels + 1):
            f0, f1, f2 = pts[m - 1], pts[m], pts[m + 1]
            fb[m - 1] = np.maximum(0, np.minimum((ff - f0) / (f1 - f0), (f2 - ff) / (f2 - f1)))
        return np.log10(fb @ mag + 1e-6)
    ma, mb = mel(a), mel(b)
    m = min(ma.shape[1], mb.shape[1])
    return float(np.corrcoef(ma[:, :m].reshape(-1), mb[:, :m].reshape(-1))[0, 1])

def main():
    cfg = json.loads((FP32_DIR / "config.json").read_text())
    c = np.load(FP32_DIR / "constants.npz")
    null_spk = c["null_spk"].astype(np.float32)[None]
    null_style = c["null_style"].astype(np.float32)[None]
    vocab, bos, eos, pad = cfg["vocab"], cfg["bos_id"], cfg["eos_id"], cfg["pad_id"]
    fps = float(cfg.get("flow_fps", 24000 / 256 / 6))
    data = json.loads(VOICES.read_text())
    v = data["presets"]["Minh Quân"]
    spk = np.asarray(v["speaker_emb"], np.float32).reshape(1, -1)
    style = np.asarray(v["style"], np.float32).reshape(1, 50, 256)
    ph = phonemize_text_with_emotions(TEXT)
    ids = np.array([[bos] + [vocab[ch] for ch in ph if ch in vocab] + [eos]], dtype=np.int64)
    mask = ids != pad
    null_ids = np.array([[bos, eos]], dtype=np.int64)
    nmask = null_ids != pad

    S = {}
    for g, fn in [("text32", FP32_DIR / "text_encoder.onnx"), ("text8", D / "text_encoder.int8.onnx"),
                  ("text16", D / "text_encoder.fp16.onnx"),
                  ("ve32", FP32_DIR / "vector_estimator.onnx"), ("ve8", D / "vector_estimator.int8.onnx"),
                  ("ve16", D / "vector_estimator.fp16.onnx"),
                  ("dec32", FP32_DIR / "codec_decoder.onnx"), ("dec8", D / "codec_decoder.int8.onnx"),
                  ("dec16", D / "codec_decoder.fp16.onnx")]:
        S[g] = sess(fn)
    dur = sess(FP32_DIR / "duration_predictor.onnx")
    ctx32 = S["text32"].run(None, {"ids": ids, "style": style})[0]
    log_s = float(dur.run(None, {"ctx": ctx32, "ctx_mask": mask, "spk": spk})[0][0])
    T = max(2, int(round(math.exp(log_s) * fps)))
    rng = np.random.default_rng(SEED)
    x0 = rng.standard_normal((1, 144, T)).astype(np.float32)

    def run(s_text, s_ve, s_dec):
        ctx = s_text.run(None, {"ids": ids, "style": style})[0]
        nctx = s_text.run(None, {"ids": null_ids, "style": null_style})[0]
        x = x0.copy()
        u = np.linspace(0.0, 1.0, STEPS + 1, dtype=np.float64)
        for i in range(STEPS):
            t = np.array([u[i]], dtype=np.float32)
            vv = s_ve.run(None, {"x": x, "t": t, "ctx": ctx, "ctx_mask": mask, "spk": spk, "style": style})[0]
            vu = s_ve.run(None, {"x": x, "t": t, "ctx": nctx, "ctx_mask": nmask,
                                 "spk": null_spk, "style": null_style})[0]
            vv = vu + CFG * (vv - vu)
            x = x + np.float32(u[i + 1] - u[i]) * vv
        w = s_dec.run(None, {"x": x})[0][0, 0]
        return trim_and_fade(np.clip(w, -1.0, 1.0).astype(np.float32), SR)

    ref = run(S["text32"], S["ve32"], S["dec32"])
    variants = [
        ("SHIPPED  text8/ve16/dec8", S["text8"], S["ve16"], S["dec8"]),
        ("         text16/ve16/dec8", S["text16"], S["ve16"], S["dec8"]),
        ("         text8/ve16/dec32", S["text8"], S["ve16"], S["dec32"]),
        ("         text8/ve8/dec8 (all-INT8)", S["text8"], S["ve8"], S["dec8"]),
        ("         text16/ve16/dec16", S["text16"], S["ve16"], S["dec16"]),
    ]
    for name, a, b_, d_ in variants:
        w = run(a, b_, d_)
        n = min(len(ref), len(w))
        x, y = ref[:n].astype(np.float64), w[:n].astype(np.float64)
        err = x - y
        snr = 10 * np.log10(np.sum(x ** 2) / max(np.sum(err ** 2), 1e-20))
        corr = float(np.corrcoef(x, y)[0, 1])
        print(f"{name}: SNR={snr:6.2f} dB corr={corr:.5f} mel-corr={mel_corr(x, y):.5f} RMS={np.sqrt(np.mean(y**2)):.4f}")

if __name__ == "__main__":
    main()

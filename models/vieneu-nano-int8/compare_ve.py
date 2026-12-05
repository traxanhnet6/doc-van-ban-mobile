#!/usr/bin/env python3
"""Compare Euler-loop output: FP32 VE vs INT8 VE vs FP16 VE (identical x0/T/ctx).
Also log-mel spectrogram similarity (perceptual proxy) + FP16 single-step error."""
import json, math
from pathlib import Path
import numpy as np
import onnxruntime as ort
from scipy.signal import stft

FP32_DIR = Path("/home/hatch/workspace/.cache/huggingface/hub/models--pnnbao-ump--VieNeu-TTS-v3-Nano"
                "/snapshots/aba295eb96a6fa6003ebe417cc1f2802a7adc1dc")
INT8_DIR = Path(__file__).resolve().parent
VOICES = Path("/home/hatch/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json")
TEXT = "Xin chào các bạn, đây là bản thử nghiệm giọng nói tiếng Việt trên điện thoại di động."
SEED, SR = 42, 24000

from vieneu_utils.phonemize_text import phonemize_text_with_emotions
from vieneu_utils.core_utils import trim_and_fade

def sess(path):
    so = ort.SessionOptions(); so.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
    so.log_severity_level = 3
    return ort.InferenceSession(str(path), so, providers=["CPUExecutionProvider"])

def mel_spec(wav, sr=SR, n_fft=1024, hop=256, n_mels=80):
    _, _, Z = stft(wav, fs=sr, window="hann", nperseg=n_fft, noverlap=n_fft - hop,
                   nfft=n_fft, boundary=None, padded=False)
    mag = np.abs(Z) ** 2
    # mel filterbank (HTK)
    def hz2mel(f): return 2595 * np.log10(1 + f / 700)
    def mel2hz(m): return 700 * (10 ** (m / 2595) - 1)
    lo, hi = hz2mel(0), hz2mel(sr / 2)
    pts = mel2hz(np.linspace(lo, hi, n_mels + 2))
    fft_freqs = np.linspace(0, sr / 2, n_fft // 2 + 1)
    fb = np.zeros((n_mels, n_fft // 2 + 1))
    for m in range(1, n_mels + 1):
        f0, f1, f2 = pts[m - 1], pts[m], pts[m + 1]
        up = (fft_freqs - f0) / (f1 - f0); dn = (f2 - fft_freqs) / (f2 - f1)
        fb[m - 1] = np.maximum(0, np.minimum(up, dn))
    mel = np.log10(fb @ mag + 1e-6)
    return mel

def report(name, ref, x):
    n = min(len(ref), len(x)); a, b = ref[:n].astype(np.float64), x[:n].astype(np.float64)
    err = a - b
    snr = 10 * np.log10(np.sum(a ** 2) / max(np.sum(err ** 2), 1e-20))
    corr = float(np.corrcoef(a, b)[0, 1])
    ma, mb = mel_spec(a), mel_spec(b)
    m = min(ma.shape[1], mb.shape[1]); ma, mb = ma[:, :m], mb[:, :m]
    mcorr = float(np.corrcoef(ma.reshape(-1), mb.reshape(-1))[0, 1])
    mrmse = float(np.sqrt(np.mean((ma - mb) ** 2)))
    print(f"{name:22s} wav SNR={snr:7.2f} dB corr={corr:.5f} | log-mel corr={mcorr:.5f} RMSE={mrmse:.3f} "
          f"| RMS={np.sqrt(np.mean(b**2)):.4f} len={len(x)/SR:.2f}s")
    return snr, corr, mcorr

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

    s_text = sess(FP32_DIR / "text_encoder.onnx")
    s_dec = sess(FP32_DIR / "codec_decoder.onnx")
    ve32 = sess(FP32_DIR / "vector_estimator.onnx")
    ve8 = sess(INT8_DIR / "vector_estimator.int8.onnx")
    ve16 = sess(INT8_DIR / "vector_estimator.fp16.onnx")
    ctx = s_text.run(None, {"ids": ids, "style": style})[0]
    null_ids = np.array([[bos, eos]], dtype=np.int64)
    nctx = s_text.run(None, {"ids": null_ids, "style": null_style})[0]
    nmask = null_ids != pad
    s_dur = sess(FP32_DIR / "duration_predictor.onnx")
    log_s = float(s_dur.run(None, {"ctx": ctx, "ctx_mask": mask, "spk": spk})[0][0])
    T = max(2, int(round(math.exp(log_s) * fps)))
    rng = np.random.default_rng(SEED)
    x0 = rng.standard_normal((1, 144, T)).astype(np.float32)

    # single-step FP16 error at t=0.5
    t = np.array([0.5], dtype=np.float32)
    kw = {"x": x0, "t": t, "ctx": ctx, "ctx_mask": mask, "spk": spk, "style": style}
    a, b = ve32.run(None, kw)[0], ve16.run(None, kw)[0]
    err = a.astype(np.float64) - b.astype(np.float64)
    print(f"FP16 VE single-step t=0.5: rel-RMSE={np.sqrt(np.mean(err**2))/(np.sqrt(np.mean(a.astype(np.float64)**2))+1e-12):.5f} "
          f"SNR={10*np.log10(np.sum(a.astype(np.float64)**2)/max(np.sum(err**2),1e-20)):.1f} dB")

    def euler(ve):
        xx = x0.copy()
        u = np.linspace(0.0, 1.0, 17, dtype=np.float64)
        for i in range(16):
            tt = np.array([u[i]], dtype=np.float32)
            vv = ve.run(None, {"x": xx, "t": tt, "ctx": ctx, "ctx_mask": mask, "spk": spk, "style": style})[0]
            vu = ve.run(None, {"x": xx, "t": tt, "ctx": nctx, "ctx_mask": nmask,
                               "spk": null_spk, "style": null_style})[0]
            vv = vu + 3.0 * (vv - vu)
            xx = xx + np.float32(u[i + 1] - u[i]) * vv
        w = s_dec.run(None, {"x": xx})[0][0, 0]
        return trim_and_fade(np.clip(w, -1.0, 1.0).astype(np.float32), SR)

    import time
    for name, ve in [("FP32 (ref)", ve32), ("INT8", ve8), ("FP16", ve16)]:
        t0 = time.time(); w = euler(ve); dt = time.time() - t0
        if name.startswith("FP32"): ref = w; print(f"{name}: {dt:.1f}s  RMS={np.sqrt(np.mean(w.astype(np.float64)**2)):.4f}")
        else: report(name, ref, w); print(f"   euler time {dt:.1f}s")

    import soundfile as sf
    sf.write(str(INT8_DIR / "sample_euler_fp32.wav"), ref, SR)

if __name__ == "__main__":
    main()

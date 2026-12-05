#!/usr/bin/env python3
"""Per-graph INT8 vs FP32 comparison with IDENTICAL inputs (isolates each graph)."""
import json, math
from pathlib import Path
import numpy as np
import onnxruntime as ort

FP32_DIR = Path("/home/hatch/workspace/.cache/huggingface/hub/models--pnnbao-ump--VieNeu-TTS-v3-Nano"
                "/snapshots/aba295eb96a6fa6003ebe417cc1f2802a7adc1dc")
INT8_DIR = Path(__file__).resolve().parent
VOICES = Path("/home/hatch/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json")
TEXT = "Xin chào các bạn, đây là bản thử nghiệm giọng nói tiếng Việt trên điện thoại di động."
SEED, SR = 42, 24000

from vieneu_utils.phonemize_text import phonemize_text_with_emotions

def sess(d, name, suffix=""):
    so = ort.SessionOptions(); so.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
    so.log_severity_level = 3
    return ort.InferenceSession(str(d / f"{name}{suffix}.onnx"), so, providers=["CPUExecutionProvider"])

def cmp(name, a, b):
    a = np.asarray(a, np.float64).reshape(-1); b = np.asarray(b, np.float64).reshape(-1)
    n = min(len(a), len(b)); a, b = a[:n], b[:n]
    err = a - b
    snr = 10 * np.log10(np.sum(a ** 2) / max(np.sum(err ** 2), 1e-20))
    corr = float(np.corrcoef(a, b)[0, 1]) if np.std(a) > 0 and np.std(b) > 0 else float("nan")
    rel = np.sqrt(np.mean(err ** 2)) / (np.sqrt(np.mean(a ** 2)) + 1e-12)
    print(f"{name:28s} SNR={snr:7.2f} dB  corr={corr:.5f}  rel-RMSE={rel:.4f}  max|d|={np.max(np.abs(err)):.4f}")
    return snr, corr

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

    f = {g: sess(FP32_DIR, g) for g in ["text_encoder", "duration_predictor", "vector_estimator", "codec_decoder"]}
    q = {g: sess(INT8_DIR, g, ".int8") for g in ["text_encoder", "duration_predictor", "vector_estimator", "codec_decoder"]}

    # 1. text_encoder
    ctx32 = f["text_encoder"].run(None, {"ids": ids, "style": style})[0]
    ctx8 = q["text_encoder"].run(None, {"ids": ids, "style": style})[0]
    cmp("text_encoder ctx", ctx32, ctx8)
    null_ids = np.array([[bos, eos]], dtype=np.int64)
    nctx32 = f["text_encoder"].run(None, {"ids": null_ids, "style": null_style})[0]
    nctx8 = q["text_encoder"].run(None, {"ids": null_ids, "style": null_style})[0]
    nmask = null_ids != pad

    # 2. duration_predictor (same ctx input -> isolate)
    log32 = float(f["duration_predictor"].run(None, {"ctx": ctx32, "ctx_mask": mask, "spk": spk})[0][0])
    log8 = float(q["duration_predictor"].run(None, {"ctx": ctx32, "ctx_mask": mask, "spk": spk})[0][0])
    print(f"duration log_s: fp32={log32:.4f} int8={log8:.4f} (secs {math.exp(log32):.3f} vs {math.exp(log8):.3f})")

    # 3. vector_estimator single step, identical inputs, t=0.5 and t=0.0
    T = max(2, int(round(math.exp(log32) * fps)))
    rng = np.random.default_rng(SEED)
    x0 = rng.standard_normal((1, 144, T)).astype(np.float32)
    for tval in (0.0, 0.5, 0.9):
        t = np.array([tval], dtype=np.float32)
        kw = {"x": x0, "t": t, "ctx": ctx32, "ctx_mask": mask, "spk": spk, "style": style}
        v32 = f["vector_estimator"].run(None, kw)[0]
        v8 = q["vector_estimator"].run(None, kw)[0]
        cmp(f"vector_estimator t={tval} (cond)", v32, v8)
        kwu = {"x": x0, "t": t, "ctx": nctx32, "ctx_mask": nmask, "spk": null_spk, "style": null_style}
        vu32 = f["vector_estimator"].run(None, kwu)[0]
        vu8 = q["vector_estimator"].run(None, kwu)[0]
        cmp(f"vector_estimator t={tval} (uncond)", vu32, vu8)
        # CFG-combined velocity (what the sampler actually uses)
        cmp(f"vector_estimator t={tval} (CFG x3)", vu32 + 3.0 * (v32 - vu32), vu8 + 3.0 * (v8 - vu8))

    # 4. codec_decoder, identical latent
    x = rng.standard_normal((1, 144, T)).astype(np.float32)
    w32 = f["codec_decoder"].run(None, {"x": x})[0]
    w8 = q["codec_decoder"].run(None, {"x": x})[0]
    cmp("codec_decoder wav", w32, w8)

    # 5. Euler loop divergence: same x0, same T, same ctx (FP32 ctx) — only VE differs
    def euler(ve, ctx, nmask_ctx, nctx):
        xx = x0.copy()
        u = np.linspace(0.0, 1.0, 17, dtype=np.float64)
        for i in range(16):
            t = np.array([u[i]], dtype=np.float32)
            vv = ve.run(None, {"x": xx, "t": t, "ctx": ctx, "ctx_mask": mask, "spk": spk, "style": style})[0]
            vu = ve.run(None, {"x": xx, "t": t, "ctx": nctx, "ctx_mask": nmask_ctx,
                               "spk": null_spk, "style": null_style})[0]
            vv = vu + 3.0 * (vv - vu)
            xx = xx + np.float32(u[i + 1] - u[i]) * vv
        return xx
    x32 = euler(f["vector_estimator"], ctx32, nmask, nctx32)
    x8 = euler(q["vector_estimator"], ctx32, nmask, nctx32)
    cmp("euler latent after 16 steps", x32, x8)
    w32 = f["codec_decoder"].run(None, {"x": x32})[0]
    w8 = q["codec_decoder"].run(None, {"x": x8})[0]
    cmp("euler->FP32-dec wav", w32, w8)
    w8b = q["codec_decoder"].run(None, {"x": x32})[0]
    cmp("FP32 latent -> INT8-dec wav", w32, w8b)

if __name__ == "__main__":
    main()

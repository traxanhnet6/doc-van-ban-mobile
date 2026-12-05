#!/usr/bin/env python3
"""Final end-to-end check of the SHIPPED bundle vs FP32.

Shipped: text_encoder.fp16 + duration_predictor.int8 + vector_estimator.fp16
         + codec_decoder.int8 (+ config.json + constants.npz, inference-only keys).
Same text/voice/seed; FP32 duration/T/noise forced identical so waveforms align.
"""
import json, math, time
from pathlib import Path
import numpy as np
import onnxruntime as ort
import soundfile as sf

FP32_DIR = Path("/home/hatch/workspace/.cache/huggingface/hub/models--pnnbao-ump--VieNeu-TTS-v3-Nano"
                "/snapshots/aba295eb96a6fa6003ebe417cc1f2802a7adc1dc")
SHIP = Path(__file__).resolve().parent
VOICES = Path("/home/hatch/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json")
TEXT = "Xin chào các bạn, đây là bản thử nghiệm giọng nói tiếng Việt trên điện thoại di động."
SEED, STEPS, CFG, SR = 42, 16, 3.0, 24000

from vieneu_utils.phonemize_text import phonemize_text_with_emotions
from vieneu_utils.core_utils import trim_and_fade

def sess(path):
    so = ort.SessionOptions(); so.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
    so.log_severity_level = 3
    return ort.InferenceSession(str(path), so, providers=["CPUExecutionProvider"])

def build(filemap):
    cfg = json.loads((filemap["dir"] / "config.json").read_text())
    c = np.load(filemap["dir"] / "constants.npz")
    e = {}
    e["cfg"] = cfg
    e["null_spk"] = c["null_spk"].astype(np.float32)[None]
    e["null_style"] = c["null_style"].astype(np.float32)[None]
    e["vocab"], e["bos"], e["eos"], e["pad"] = cfg["vocab"], cfg["bos_id"], cfg["eos_id"], cfg["pad_id"]
    e["fps"] = float(cfg.get("flow_fps", 24000 / 256 / 6))
    for k, f in filemap["graphs"].items():
        e[k] = sess(filemap["dir"] / f)
    null_ids = np.array([[e["bos"], e["eos"]]], dtype=np.int64)
    e["null_ctx"] = e["text"].run(None, {"ids": null_ids, "style": e["null_style"]})[0]
    e["null_mask"] = null_ids != e["pad"]
    return e

def infer(e, ph, spk, style, T, x0):
    ids = np.array([[e["bos"]] + [e["vocab"][ch] for ch in ph if ch in e["vocab"]] + [e["eos"]]], dtype=np.int64)
    mask = ids != e["pad"]
    ctx = e["text"].run(None, {"ids": ids, "style": style})[0]
    x = x0.copy()
    u = np.linspace(0.0, 1.0, STEPS + 1, dtype=np.float64)
    for i in range(STEPS):
        t = np.array([u[i]], dtype=np.float32)
        v = e["ve"].run(None, {"x": x, "t": t, "ctx": ctx, "ctx_mask": mask, "spk": spk, "style": style})[0]
        vu = e["ve"].run(None, {"x": x, "t": t, "ctx": e["null_ctx"], "ctx_mask": e["null_mask"],
                                "spk": e["null_spk"], "style": e["null_style"]})[0]
        v = vu + CFG * (v - vu)
        x = x + np.float32(u[i + 1] - u[i]) * v
    wav = e["dec"].run(None, {"x": x})[0][0, 0]
    return trim_and_fade(np.clip(wav, -1.0, 1.0).astype(np.float32), SR)

def main():
    data = json.loads(VOICES.read_text())
    v = data["presets"]["Minh Quân"]
    spk = np.asarray(v["speaker_emb"], np.float32).reshape(1, -1)
    style = np.asarray(v["style"], np.float32).reshape(1, 50, 256)
    ph = phonemize_text_with_emotions(TEXT)

    fp32 = build({"dir": FP32_DIR, "graphs": {"text": "text_encoder.onnx", "dur": "duration_predictor.onnx",
                                               "ve": "vector_estimator.onnx", "dec": "codec_decoder.onnx"}})
    ship = build({"dir": SHIP, "graphs": {"text": "text_encoder.fp16.onnx", "dur": "duration_predictor.int8.onnx",
                                           "ve": "vector_estimator.fp16.onnx", "dec": "codec_decoder.int8.onnx"}})
    # shared T + x0 from FP32 duration (so outputs align sample-wise)
    ids = np.array([[fp32["bos"]] + [fp32["vocab"][ch] for ch in ph if ch in fp32["vocab"]] + [fp32["eos"]]], dtype=np.int64)
    mask = ids != fp32["pad"]
    ctx = fp32["text"].run(None, {"ids": ids, "style": style})[0]
    log_s = float(fp32["dur"].run(None, {"ctx": ctx, "ctx_mask": mask, "spk": spk})[0][0])
    T = max(2, int(round(math.exp(log_s) * fp32["fps"])))
    rng = np.random.default_rng(SEED)
    x0 = rng.standard_normal((1, 144, T)).astype(np.float32)
    print(f"T={T} frames (~{math.exp(log_s):.2f}s)")

    t0 = time.time(); w32 = infer(fp32, ph, spk, style, T, x0); t32 = time.time() - t0
    t0 = time.time(); wsh = infer(ship, ph, spk, style, T, x0); tsh = time.time() - t0
    n = min(len(w32), len(wsh))
    a, b = w32[:n].astype(np.float64), wsh[:n].astype(np.float64)
    err = a - b
    snr = 10 * np.log10(np.sum(a ** 2) / max(np.sum(err ** 2), 1e-20))
    corr = float(np.corrcoef(a, b)[0, 1])
    print(f"FP32 : {t32:.1f}s len={len(w32)/SR:.2f}s RMS={np.sqrt(np.mean(a**2)):.4f}")
    print(f"SHIP : {tsh:.1f}s len={len(wsh)/SR:.2f}s RMS={np.sqrt(np.mean(b**2)):.4f}")
    print(f"SHIP vs FP32: SNR={snr:.2f} dB corr={corr:.5f} max|diff|={np.max(np.abs(err)):.4f}")
    sf.write(str(SHIP / "sample_fp32.wav"), w32, SR)
    sf.write(str(SHIP / "sample_shipped.wav"), wsh, SR)
    print("saved sample_fp32.wav, sample_shipped.wav")

if __name__ == "__main__":
    main()

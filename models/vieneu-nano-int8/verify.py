#!/usr/bin/env python3
"""Verify INT8 Nano graphs vs FP32: full inference, same text/voice/seed.

Pipeline mirrors OnnxV3NanoEngine.infer (vieneu/v3nano.py):
  text_encoder -> duration_predictor -> vector_estimator (16 Euler steps x2 CFG)
  -> codec_decoder, with _trim_and_fade.
"""
import json, math, time
from pathlib import Path
import numpy as np
import onnxruntime as ort

FP32_DIR = Path("/home/hatch/workspace/.cache/huggingface/hub/models--pnnbao-ump--VieNeu-TTS-v3-Nano"
                "/snapshots/aba295eb96a6fa6003ebe417cc1f2802a7adc1dc")
INT8_DIR = Path(__file__).resolve().parent
VOICES = Path("/home/hatch/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json")
TEXT = "Xin chào các bạn, đây là bản thử nghiệm giọng nói tiếng Việt trên điện thoại di động."
VOICE = "Minh Quân"
SEED, STEPS, CFG, SR = 42, 16, 3.0, 24000

from vieneu_utils.phonemize_text import phonemize_text_with_emotions
from vieneu_utils.core_utils import trim_and_fade

class Engine:
    def __init__(self, d: Path, suffix: str = ""):
        cfg = json.loads((d / "config.json").read_text())
        c = np.load(d / "constants.npz")
        self.null_spk = c["null_spk"].astype(np.float32)[None]
        self.null_style = c["null_style"].astype(np.float32)[None]
        self.vocab, self.bos, self.eos, self.pad = cfg["vocab"], cfg["bos_id"], cfg["eos_id"], cfg["pad_id"]
        self.fps = float(cfg.get("flow_fps", 24000 / 256 / 6))
        so = ort.SessionOptions(); so.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
        so.log_severity_level = 3
        kw = dict(sess_options=so, providers=["CPUExecutionProvider"])
        self.s_text = ort.InferenceSession(str(d / f"text_encoder{suffix}.onnx"), **kw)
        self.s_dur = ort.InferenceSession(str(d / f"duration_predictor{suffix}.onnx"), **kw)
        self.s_ve = ort.InferenceSession(str(d / f"vector_estimator{suffix}.onnx"), **kw)
        self.s_dec = ort.InferenceSession(str(d / f"codec_decoder{suffix}.onnx"), **kw)
        null_ids = np.array([[self.bos, self.eos]], dtype=np.int64)
        self._null_ctx = self.s_text.run(None, {"ids": null_ids, "style": self.null_style})[0]
        self._null_mask = null_ids != self.pad

    def encode_phones(self, phones: str):
        ids = [self.bos] + [self.vocab[ch] for ch in phones if ch in self.vocab] + [self.eos]
        return np.array([ids], dtype=np.int64)

    def infer(self, phonemes, spk, style):
        spk = np.asarray(spk, np.float32).reshape(1, -1)
        style = np.asarray(style, np.float32).reshape(1, 50, 256)
        ids = self.encode_phones(phonemes); mask = ids != self.pad
        ctx = self.s_text.run(None, {"ids": ids, "style": style})[0]
        log_s = float(self.s_dur.run(None, {"ctx": ctx, "ctx_mask": mask, "spk": spk})[0][0])
        secs = min(math.exp(log_s), 15.0)
        T = max(2, int(round(secs * self.fps)))
        rng = np.random.default_rng(SEED)
        x = rng.standard_normal((1, 144, T)).astype(np.float32)
        u = np.linspace(0.0, 1.0, STEPS + 1, dtype=np.float64)
        for i in range(STEPS):
            t = np.array([u[i]], dtype=np.float32)
            v = self.s_ve.run(None, {"x": x, "t": t, "ctx": ctx, "ctx_mask": mask,
                                     "spk": spk, "style": style})[0]
            vu = self.s_ve.run(None, {"x": x, "t": t, "ctx": self._null_ctx, "ctx_mask": self._null_mask,
                                      "spk": self.null_spk, "style": self.null_style})[0]
            v = vu + CFG * (v - vu)
            x = x + np.float32(u[i + 1] - u[i]) * v
        wav = self.s_dec.run(None, {"x": x})[0][0, 0]
        return trim_and_fade(np.clip(wav, -1.0, 1.0).astype(np.float32), SR), ctx, T, secs

def main():
    print("Loading voice", VOICE, "...", flush=True)
    data = json.loads(VOICES.read_text())
    v = data["presets"][VOICE]
    spk = np.asarray(v["speaker_emb"], np.float32)
    style = np.asarray(v["style"], np.float32)
    print(f"voice: spk {spk.shape}, style {style.shape}", flush=True)
    ph = phonemize_text_with_emotions(TEXT)
    print("text:", TEXT, "\nphonemes:", ph, flush=True)

    print("Loading FP32 engine ...", flush=True)
    fp32 = Engine(FP32_DIR)
    print("Loading INT8 engine ...", flush=True)
    int8 = Engine(INT8_DIR, suffix=".int8")

    t0 = time.time(); wav32, ctx32, T, secs = fp32.infer(ph, spk, style); t32 = time.time() - t0
    t0 = time.time(); wav8, ctx8, _, _ = int8.infer(ph, spk, style); t8 = time.time() - t0
    print(f"frames T={T} (~{secs:.2f}s target) | FP32 {t32:.1f}s | INT8 {t8:.1f}s", flush=True)

    n = min(len(wav32), len(wav8))
    a, b = wav32[:n].astype(np.float64), wav8[:n].astype(np.float64)
    err = a - b
    snr = 10 * np.log10(np.sum(a ** 2) / max(np.sum(err ** 2), 1e-20))
    corr = float(np.corrcoef(a, b)[0, 1])
    ctx_corr = float(np.corrcoef(ctx32.reshape(-1), ctx8.reshape(-1))[0, 1])
    print(f"len fp32={len(wav32)} ({len(wav32)/SR:.2f}s) int8={len(wav8)} ({len(wav8)/SR:.2f}s)")
    print(f"RMS fp32={np.sqrt(np.mean(a**2)):.4f} int8={np.sqrt(np.mean(b**2)):.4f} "
          f"max|diff|={np.max(np.abs(err)):.4f}")
    print(f"WAV SNR={snr:.2f} dB  corr={corr:.5f} | ctx corr={ctx_corr:.5f}")

    import soundfile as sf
    sf.write(str(INT8_DIR / "sample_fp32.wav"), wav32, SR)
    sf.write(str(INT8_DIR / "sample_int8.wav"), wav8, SR)
    print("wavs saved: sample_fp32.wav, sample_int8.wav")

if __name__ == "__main__":
    main()

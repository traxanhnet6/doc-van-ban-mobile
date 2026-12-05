#!/usr/bin/env python3
"""Quantize VieNeu-TTS v3 Nano inference graphs to INT8 (dynamic, QInt8).

Mirrors the Turbo onnx_int8 approach (DynamicQuantizeLinear + MatMulInteger).
FP32 source: HF cache snapshot of pnnbao-ump/VieNeu-TTS-v3-Nano.
"""
import os, shutil, time
from pathlib import Path
from onnxruntime.quantization import quantize_dynamic, QuantType

SRC = Path("/home/hatch/workspace/.cache/huggingface/hub/models--pnnbao-ump--VieNeu-TTS-v3-Nano"
           "/snapshots/aba295eb96a6fa6003ebe417cc1f2802a7adc1dc")
OUT = Path(__file__).resolve().parent
GRAPHS = ["text_encoder", "duration_predictor", "vector_estimator", "codec_decoder"]

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for g in GRAPHS:
        src = SRC / f"{g}.onnx"
        dst = OUT / f"{g}.int8.onnx"
        print(f"== {g}: {os.path.getsize(src)/1e6:.2f} MB -> ", flush=True)
        t0 = time.time()
        quantize_dynamic(model_input=str(src), model_output=str(dst),
                         weight_type=QuantType.QInt8)
        print(f"   {os.path.getsize(dst)/1e6:.2f} MB in {time.time()-t0:.1f}s "
              f"({os.path.getsize(dst)/os.path.getsize(src)*100:.1f}%)", flush=True)
    # config + constants (inference-only keys)
    shutil.copyfile(SRC / "config.json", OUT / "config.json")
    print("config.json copied")

if __name__ == "__main__":
    main()

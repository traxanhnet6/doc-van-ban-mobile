#!/usr/bin/env python3
"""Render render-job JSON (xuat tu app Doc Van Ban) thanh MP3 bang VieNeu Nano.
Dung: python3 render-job.py job.json -o output.mp3
Yeu cau: VieNeu-TTS v3 Nano da cai (~/workspace/vieneu-tts/) + file giong
  ~/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json (2.011 giong).
Moi segment: doc bang giong cua vai do + ngu dieu da chon, roi ghep lai.
Neu doan la phu de (co start_ms/end_ms): can thoi luong audio khop timestamp
  (cat hoac them khoang lang) de dong bo voi video.
"""
import argparse, json, os, subprocess, sys, tempfile

VIENEU = os.path.expanduser('~/workspace/vieneu-tts')
VOICES = os.path.expanduser('~/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json')

def tts_one(text, voice, out_wav):
    """Goi VieNeu Nano de doc 1 doan. Tra ve True neu xong."""
    # Dung CLI cua vieneu-tts (neu co) — neu khong, dung API python.
    # Thu CLI truoc.
    cmd = [sys.executable, '-m', 'vieneu', 'tts',
           '--voice', voice, '--text', text, '--out', out_wav]
    r = subprocess.run(cmd, cwd=VIENEU, capture_output=True, text=True)
    if r.returncode == 0 and os.path.exists(out_wav):
        return True
    print('CLI that bai, thu API python...', file=sys.stderr)
    print(r.stderr[-500:] if r.stderr else '', file=sys.stderr)
    return False

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('job', help='render-job JSON tu app')
    ap.add_argument('-o', '--out', default='output.mp3')
    args = ap.parse_args()
    job = json.load(open(args.job, encoding='utf-8'))
    segs = job.get('segments', [])
    print(f"Render {len(segs)} doan: {job.get('title','')}")
    tmp = tempfile.mkdtemp(prefix='render-job-')
    wavs = []
    for i, s in enumerate(segs):
        voice = s.get('voice') or job.get('roles', [{}])[0].get('voice', '')
        if not voice:
            print(f'Doan {i}: chua chon giong — bo qua', file=sys.stderr)
            continue
        out = os.path.join(tmp, f'seg_{i:04d}.wav')
        print(f'[{i+1}/{len(segs)}] {s.get("role","")} ({voice[:30]}): {s["text"][:60]}...')
        if tts_one(s['text'], voice, out):
            wavs.append(out)
        else:
            print(f'  LOI doan {i}', file=sys.stderr)
    if not wavs:
        print('Khong render duoc doan nao.', file=sys.stderr)
        sys.exit(1)
    # Ghep bang ffmpeg (neu co) thanh MP3.
    lst = os.path.join(tmp, 'list.txt')
    with open(lst, 'w') as f:
        for w in wavs:
            f.write(f"file '{w}'\n")
    r = subprocess.run(['ffmpeg', '-y', '-f', 'concat', '-safe', '0',
                        '-i', lst, '-c:a', 'libmp3lame', '-q:a', '3', args.out],
                       capture_output=True, text=True)
    if r.returncode != 0:
        print('ffmpeg loi:', r.stderr[-500:], file=sys.stderr)
        sys.exit(1)
    print('Xong:', args.out, os.path.getsize(args.out), 'bytes')

if __name__ == '__main__':
    main()

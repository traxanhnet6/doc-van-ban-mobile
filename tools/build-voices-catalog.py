#!/usr/bin/env python3
"""Trich xuat danh muc giong gon nhe tu file voices-voice1-nano.json (233MB)
Chi lay: ten, gioi tinh, mo ta. Bo speaker_emb + style (nang).
Doc file dang text (233MB) roi regex — khong json.load toan bo (se OOM)."""
import re, json, sys

SRC = '/home/hatch/workspace/vids-voiceover-vieneu-nano/voices-voice1-nano.json'
DST = '/home/hatch/workspace/doc-van-ban-mobile/app/assets/voices-catalog.json'

print('Doc file...', flush=True)
with open(SRC, 'r', encoding='utf-8') as f:
    text = f.read()
print('Da doc:', len(text), 'ky tu', flush=True)

# Moi preset: "Ten": {"description": "...", "gender": "male|female", "ref_seconds": ...
pat = re.compile(r'"((?:[^"\\]|\\.)+)":\s*\{\s*"description":\s*"((?:[^"\\]|\\.)*)",\s*"gender":\s*"((?:[^"\\]|\\.)*)"')
voices = []
for m in pat.finditer(text):
    name = json.loads('"%s"' % m.group(1))
    desc = json.loads('"%s"' % m.group(2))
    gender = json.loads('"%s"' % m.group(3))
    # Bo qua 'meta' va 'default_voice' (khong phai preset)
    if name in ('meta', 'default_voice'):
        continue
    voices.append({'name': name, 'gender': gender, 'desc': desc})

print('Tim thay:', len(voices), 'giong', flush=True)
if len(voices) != 2011:
    print('CANH BAO: so giong != 2011!', flush=True)

# Sap xep theo ten
voices.sort(key=lambda v: v['name'].lower())
male = sum(1 for v in voices if v['gender'] == 'male')
female = sum(1 for v in voices if v['gender'] == 'female')
print('Nam:', male, 'Nu:', female, flush=True)

import os
os.makedirs(os.path.dirname(DST), exist_ok=True)
with open(DST, 'w', encoding='utf-8') as f:
    json.dump({'total': len(voices), 'voices': voices}, f, ensure_ascii=False, separators=(',', ':'))
print('Da ghi:', DST, os.path.getsize(DST), 'bytes', flush=True)
print('Vi du 3 giong dau:', voices[:3], flush=True)

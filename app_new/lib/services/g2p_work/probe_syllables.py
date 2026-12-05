# -*- coding: utf-8 -*-
"""Probe every generated syllable through sea-g2p in a Vietnamese carrier
phrase 'xin {syl} là' and record the middle token as the syllable's IPA."""
import json, sys, time
sys.path.insert(0, '.')
from sea_g2p import G2P

syls = json.load(open('/tmp/syllables.json'))
g = G2P(lang='vi')
out = {}
bad = []
t0 = time.time()
B = 2000
for i in range(0, len(syls), B):
    chunk = syls[i:i+B]
    texts = ['xin %s là' % s for s in chunk]
    res = g.phonemize_batch(texts, punc_norm=False)
    for s, r in zip(chunk, res):
        toks = r.split(' ')
        if len(toks) == 3 and toks[0].startswith('s') and toks[2].startswith('l'):
            out[s] = toks[1]
        else:
            bad.append((s, r))
    print(f'{i+len(chunk)}/{len(syls)}  {time.time()-t0:.1f}s  bad={len(bad)}', flush=True)

json.dump(out, open('/tmp/syll_dict_carrier.json', 'w'), ensure_ascii=False)
json.dump(bad, open('/tmp/syll_bad.json', 'w'), ensure_ascii=False)
print('kept', len(out), 'bad', len(bad))
print('sample bad:', bad[:20])

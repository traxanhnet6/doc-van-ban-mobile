# -*- coding: utf-8 -*-
"""Compress the fitted onset map to (base onset IPA + w-glide rhyme set) and
verify the compressed fallback still reconstructs the clean dict."""
import json
from collections import Counter, defaultdict

onset_map = {tuple(k.split('|')): v for k, v in
             json.load(open('/tmp/onset_map.json')).items()}
rhyme_map = {(k.split('|')[0], int(k.split('|')[1])): v for k, v in
             json.load(open('/tmp/rhyme_map.json')).items()}
d = json.load(open('/tmp/syll_dict_carrier.json'))

# group onset values by onset
by_onset = defaultdict(Counter)
for (onset, rhyme), v in onset_map.items():
    by_onset[onset][v] += 1

base = {}
glide = defaultdict(set)   # onset -> set of rhymes taking base+'w'
other = defaultdict(dict)  # onset -> {rhyme: value} for non-base non-w values
for onset, cnt in by_onset.items():
    b, _ = cnt.most_common(1)[0]
    base[onset] = b
    for (o, rhyme), v in onset_map.items():
        if o != onset or v == b:
            continue
        if v == b + 'w':
            glide[onset].add(rhyme)
        else:
            other[onset][rhyme] = v

print('base onsets:')
for k, v in sorted(base.items()):
    print(f'  {k!r}: {v!r}   glide-rhymes={len(glide[k])} other={len(other[k])}')
# is the glide set consistent across onsets?
all_glide = set()
for o, s in glide.items():
    all_glide |= s
print('union of glide rhymes:', sorted(all_glide))
for o, s in sorted(glide.items()):
    print(f'  {o}: missing-from-union={sorted(all_glide - s)}')
print('other (non-w exceptions):')
for o, dd in sorted(other.items()):
    if dd:
        print(f'  {o}: {dd}')

# verify compressed fallback reconstruction on clean dict
import sys
sys.path.insert(0, '.')
from fit_rules import decompose, is_clean, STRESS  # reuse (runs fit again; ok)

def onset_ipa(onset, rhyme):
    if rhyme in other.get(onset, {}):
        return other[onset][rhyme]
    b = base.get(onset)
    if b is None:
        return None
    if rhyme in glide.get(onset, set()):
        return b + 'w'
    return b

ok = bad = 0
okc = badc = 0
badex = []
for syl, ipa in d.items():
    dec = decompose(syl)
    if dec is None:
        continue
    onset, rhyme, tone = dec
    op = onset_ipa(onset, rhyme)
    core = rhyme_map.get((rhyme, tone))
    r = (op + 'ˈ' + core) if (op is not None and core is not None) else None
    if r == ipa:
        ok += 1
        if is_clean(ipa):
            okc += 1
    else:
        bad += 1
        if is_clean(ipa):
            badc += 1
        if len(badex) < 15:
            badex.append((syl, ipa, r))
print(f'compressed fallback ALL: {ok}/{ok+bad} = {ok/(ok+bad):.4f}')
print(f'compressed fallback CLEAN: {okc}/{okc+badc} = {okc/(okc+badc):.4f}')
for x in badex:
    print('  ', x)

json.dump(base, open('/tmp/onset_base.json', 'w'), ensure_ascii=False)
json.dump({k: sorted(v) for k, v in glide.items()},
          open('/tmp/glide_rhymes.json', 'w'), ensure_ascii=False)
json.dump({k: v for k, v in other.items() if v},
          open('/tmp/onset_other.json', 'w'), ensure_ascii=False)

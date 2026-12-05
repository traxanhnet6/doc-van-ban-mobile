# -*- coding: utf-8 -*-
"""Fit rule tables (onset->IPA, rhyme+tone->IPA) from the probed syllable
dict, and measure reconstruction accuracy. The fitted tables are the
rule-based fallback used for out-of-dictionary syllables."""
import json, re, sys
sys.path.insert(0, '.')
from gen_syllables import gen_syllables, NUCLEI, ONSETS, TONE_MARKS, apply_tone

d = json.load(open('/tmp/syll_dict_carrier.json'))

# Re-derive decomposition (onset, rhyme_key, tone) for each syllable.
# rhyme_key = (nucleus_family_index, coda) where family is identified by
# (open_spelling, closed_spelling).
def decompose(syl):
    """Return (onset, rhyme_base, tone) where rhyme_base is the toneless
    rhyme spelling (nucleus+coda) and tone 0..5. Returns None if ambiguous."""
    # find onset: longest matching onset prefix
    for onset in sorted(ONSETS, key=len, reverse=True):
        if syl.startswith(onset):
            rest = syl[len(onset):]
            # rest = toneless nucleus+coda with one tone mark (or none)
            # strip tone marks to get toneless rhyme
            base = ''.join(_strip_tone(ch) for ch in rest)
            tone = _tone_of(rest)
            if tone is None:
                return None
            # 'qu' u-sharing: rhyme 'a' after qu may be 'ua'-family; keep as-is
            return (onset, base, tone)
    return None

_TONE_TO_IDX = {}
for _v, _marks in TONE_MARKS.items():
    for _i, _m in enumerate(_marks):
        _TONE_TO_IDX[_m] = _i
_STRIP = {}
for _v, _marks in TONE_MARKS.items():
    for _m in _marks[1:]:
        _STRIP[_m] = _v

def _strip_tone(ch):
    return _STRIP.get(ch, ch)

def _tone_of(s):
    # only NON-zero marks count (base vowels are index 0 in the map)
    tones = [_TONE_TO_IDX[ch] for ch in s
             if ch in _TONE_TO_IDX and _TONE_TO_IDX[ch] > 0]
    if not tones:
        return 0
    if len(tones) == 1:
        return tones[0]
    return None  # ambiguous (shouldn't happen)

# Build tables: onset -> prefix IPA ; (rhyme_base, tone) -> core IPA
# IPA form: <onset_ipa><stress><core>  e.g. 'tʃˈaː2w'
# core includes vowel/glide/coda/tone digits, starting right after stress mark.
STRESS = ('ˈ', 'ˌ')
from collections import Counter
onset_votes = {}
rhyme_votes = {}
unparsed = []
for syl, ipa in d.items():
    dec = decompose(syl)
    if dec is None:
        unparsed.append((syl, ipa))
        continue
    onset, rhyme, tone = dec
    si = None
    for i, ch in enumerate(ipa):
        if ch in STRESS:
            si = i
            break
    if si is None:
        unparsed.append((syl, ipa))
        continue
    op, core = ipa[:si], ipa[si+1:]
    # onset key: (onset, FULL rhyme) — the glide in 'oa'/'oe' ('boa'->bw)
    # vs plain vowel 'o' ('bo'->b) depends on the whole rhyme, not 1st char.
    okey = (onset, rhyme)
    onset_votes.setdefault(okey, Counter())[op] += 1
    rhyme_votes.setdefault((rhyme, tone), Counter())[core] += 1

onset_map = {k: v.most_common(1)[0][0] for k, v in onset_votes.items()}
rhyme_map = {k: v.most_common(1)[0][0] for k, v in rhyme_votes.items()}
print('unparsed:', len(unparsed), unparsed[:10])
print('onset keys:', len(onset_map), 'rhyme keys:', len(rhyme_map))
# conflicts: keys with >1 distinct value
oc = {k: v for k, v in onset_votes.items() if len(v) > 1}
rc = {k: v for k, v in rhyme_votes.items() if len(v) > 1}
print('onset keys with conflicts:', len(oc), 'rhyme keys with conflicts:', len(rc))
print('rhyme conflicts by tone:', Counter(k[1] for k in rc))
print('onset conflicts sample:', {k: dict(v) for k, v in list(oc.items())[:8]})

# Reconstruction accuracy on the kept dict (using majority tables as fitted)
def reconstruct(syl):
    dec = decompose(syl)
    if dec is None:
        return None
    onset, rhyme, tone = dec
    okey = (onset, rhyme)
    op = onset_map.get(okey)
    core = rhyme_map.get((rhyme, tone))
    if op is None or core is None:
        return None
    return op + 'ˈ' + core  # stress always ˈ in fallback

# "clean" entries: plausible real-word readings (stress present, no English
# markers, no Vietnamese letters inside the IPA, no missing onset weirdness)
EN_MARK = ['ɑ', 'ʊ', 'θ', 'ð', 'dʒ', 'oʊ', 'aɪ', 'eɪ', 'aʊ', 'ɔɪ', 'ɪə',
           'eə', 'ʊə', 'ɜː', 'əʊ', 'ɚ', 'ɝ', 'ɾ', 'ʌ', 'ɔː']
VI_LETTERS = set('àáảãạăắằẳẵặâấầẩẫậèéẻẽẹêếềểễệìíỉĩịòóỏõọôốồổỗộơớờởỡợùúủũụưứừửữựỳýỷỹỵđ')
def is_clean(ipa):
    if not any(c in STRESS for c in ipa):
        return False
    if any(m in ipa for m in EN_MARK):
        return False
    if any(c in VI_LETTERS for c in ipa):
        return False
    return True

ok = bad = 0
ok_marked = bad_marked = 0
ok_t0 = bad_t0 = 0
ok_clean = bad_clean = 0
ok_clean_marked = bad_clean_marked = 0
badex = []
for syl, ipa in d.items():
    r = reconstruct(syl)
    dec = decompose(syl)
    tone = dec[2] if dec else None
    clean = is_clean(ipa)
    if r == ipa:
        ok += 1
        if tone == 0: ok_t0 += 1
        else: ok_marked += 1
        if clean:
            ok_clean += 1
            if tone != 0: ok_clean_marked += 1
    else:
        bad += 1
        if tone == 0: bad_t0 += 1
        else: bad_marked += 1
        if clean:
            bad_clean += 1
            if tone != 0: bad_clean_marked += 1
        if len(badex) < 25:
            badex.append((syl, ipa, r))
print(f'reconstruction ALL: {ok}/{ok+bad} = {ok/(ok+bad):.4f}')
print(f'reconstruction tone-marked: {ok_marked}/{ok_marked+bad_marked} = {ok_marked/(ok_marked+bad_marked):.4f}')
print(f'reconstruction tone-0: {ok_t0}/{ok_t0+bad_t0} = {ok_t0/(ok_t0+bad_t0):.4f}')
print(f'reconstruction CLEAN: {ok_clean}/{ok_clean+bad_clean} = {ok_clean/(ok_clean+bad_clean):.4f}')
print(f'reconstruction CLEAN tone-marked: {ok_clean_marked}/{ok_clean_marked+bad_clean_marked} = {ok_clean_marked/(ok_clean_marked+bad_clean_marked):.4f}')
for x in badex:
    print('  ', x)

json.dump({f'{k[0]}|{k[1]}': v for k, v in onset_map.items()},
          open('/tmp/onset_map.json', 'w'), ensure_ascii=False)
json.dump({f'{k[0]}|{k[1]}': v for k, v in rhyme_map.items()},
          open('/tmp/rhyme_map.json', 'w'), ensure_ascii=False)

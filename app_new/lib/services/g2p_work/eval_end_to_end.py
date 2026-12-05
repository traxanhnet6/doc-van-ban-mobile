# -*- coding: utf-8 -*-
"""End-to-end evaluation: MY normalizer + MY G2P vs live sea-g2p
phonemize_text_with_emotions on the 41 test sentences.
This is the number the Dart port will reproduce (same logic, line by line)."""
import re, sys
sys.path.insert(0, '.')
from test_sentences import TEST_SENTENCES
from ref_g2p import phonemize_normalized
from ref_normalize import normalize as my_norm, punc_norm as my_punc
from evaluate import my_phonemize, split_tokens  # noqa: F401  (reuses emotion logic w/ real Normalizer)
from vieneu_utils.phonemize_text import phonemize_text_with_emotions

# my_phonemize from evaluate.py uses the REAL Normalizer; rebuild it with mine.
from ref_g2p import phonemize_normalized as _ph
from evaluate import EMOTION_SPLIT_RE, _emotion_tag_token, ATTACHING_PUNCT
from ref_normalize import punc_norm as _pn

def my_phonemize_full(text):
    if "[" not in text and "<|emotion_" not in text:
        return _ph(my_punc(my_norm(text)))
    out = ""
    for part in EMOTION_SPLIT_RE.split(text):
        if not part:
            continue
        token = _emotion_tag_token(part) if (part.startswith("[") or part.startswith("<|")) else None
        if token is not None:
            out = (out + " " + token) if out else token
            continue
        ph = _ph(my_norm(part)) if part.strip() else ""
        if not ph:
            continue
        if not out:
            out = ph
        elif ph[0] in ATTACHING_PUNCT:
            out += ph
        else:
            out += " " + ph
    return _pn(out)

total = match = 0
exact_sent = 0
mismatches = []
for sent in TEST_SENTENCES:
    ref = phonemize_text_with_emotions(sent)
    mine = my_phonemize_full(sent)
    rt, mt = split_tokens(ref), split_tokens(mine)
    n = max(len(rt), len(mt))
    m = sum(1 for a, b in zip(rt, mt) if a == b)
    total += n
    match += m
    if ref == mine:
        exact_sent += 1
    else:
        mismatches.append((sent, ref, mine, rt, mt))

print(f'sentences: {len(TEST_SENTENCES)}  exact-match sentences: {exact_sent}')
print(f'syllable tokens: {match}/{total} = {match/total:.4f}')
print()
for sent, ref, mine, rt, mt in mismatches:
    print('SENT:', sent)
    print('  ref :', ref)
    print('  mine:', mine)
    diffs = []
    for i, (a, b) in enumerate(zip(rt, mt)):
        if a != b:
            diffs.append(f'[{i}] ref={a!r} mine={b!r}')
    if len(rt) != len(mt):
        diffs.append(f'LEN ref={len(rt)} mine={len(mt)}')
    print('  diff:', '; '.join(diffs))
    print()

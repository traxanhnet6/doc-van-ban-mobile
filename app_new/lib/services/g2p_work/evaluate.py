# -*- coding: utf-8 -*-
"""Evaluate the reference Python G2P against live sea-g2p (the exact app
function phonemize_text_with_emotions) on the 40 test sentences."""
import re, sys
sys.path.insert(0, '.')
from test_sentences import TEST_SENTENCES
from ref_g2p import phonemize_normalized
from sea_g2p import Normalizer, punc_norm
from vieneu_utils.phonemize_text import phonemize_text_with_emotions

norm = Normalizer(lang='vi')

EMOTION_TAG_TO_K = {
    "chuckle": 1, "cười": 1, "cuoi": 1,
    "sigh": 2, "thở dài": 2, "tho dai": 2,
    "clear throat": 3, "hắng giọng": 3, "hang giong": 3,
}
EMOTION_SPLIT_RE = re.compile(r"(\[[^\]]+\]|<\|emotion_\d+\|>)")
ATTACHING_PUNCT = set(".,!?;:…)]}\"'’”")

def _emotion_tag_token(tag):
    t = tag.strip()
    if t.startswith("<|"):
        return t
    inner = t[1:-1].strip().lower()
    k = EMOTION_TAG_TO_K.get(inner)
    return f"<|emotion_{k}|>" if k is not None else None

def my_phonemize(text):
    """Mirror phonemize_text_with_emotions, but with the local G2P."""
    if "[" not in text and "<|emotion_" not in text:
        return phonemize_normalized(norm.normalize(text, punc_norm=True))
    out = ""
    for part in EMOTION_SPLIT_RE.split(text):
        if not part:
            continue
        token = _emotion_tag_token(part) if (part.startswith("[") or part.startswith("<|")) else None
        if token is not None:
            out = (out + " " + token) if out else token
            continue
        ph = phonemize_normalized(norm.normalize(part, punc_norm=False)) if part.strip() else ""
        if not ph:
            continue
        if not out:
            out = ph
        elif ph[0] in ATTACHING_PUNCT:
            out += ph
        else:
            out += " " + ph
    return punc_norm(out)

def split_tokens(ipa):
    """Split IPA output into comparable tokens: syllable tokens + punctuation."""
    toks = []
    for piece in ipa.split(' '):
        if not piece:
            continue
        m = re.match(r"^(.*?)([,.!?;:…]+)$", piece)
        if m and m.group(1):
            toks.append(m.group(1))
            for ch in m.group(2):
                toks.append(ch)
        else:
            toks.append(piece)
    return toks

total = match = 0
exact_sent = 0
mismatches = []
for sent in TEST_SENTENCES:
    ref = phonemize_text_with_emotions(sent)
    mine = my_phonemize(sent)
    normalized = norm.normalize(sent, punc_norm=True)
    rt, mt = split_tokens(ref), split_tokens(mine)
    n = max(len(rt), len(mt))
    m = sum(1 for a, b in zip(rt, mt) if a == b)
    total += n
    match += m
    if ref == mine:
        exact_sent += 1
    else:
        mismatches.append((sent, normalized, ref, mine, rt, mt))

print(f'sentences: {len(TEST_SENTENCES)}  exact-match sentences: {exact_sent}')
print(f'syllable tokens: {match}/{total} = {match/total:.4f}')
print()
for sent, normalized, ref, mine, rt, mt in mismatches:
    print('SENT:', sent)
    print('  norm:', normalized)
    print('  ref :', ref)
    print('  mine:', mine)
    # per-token diffs
    diffs = []
    for i, (a, b) in enumerate(zip(rt, mt)):
        if a != b:
            diffs.append(f'[{i}] ref={a!r} mine={b!r}')
    if len(rt) != len(mt):
        diffs.append(f'LEN ref={len(rt)} mine={len(mt)}')
    print('  diff:', '; '.join(diffs))
    print()

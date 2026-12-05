# -*- coding: utf-8 -*-
"""Generate all plausible Vietnamese syllables (onset x rhyme x tone) and
probe sea-g2p in a Vietnamese carrier phrase to build the syllable->IPA dict.

Carrier: "xin {syl} là" forces Vietnamese reading for ASCII-only syllables
that are also English words (ban/an/son/...). Middle token is the reading.
"""
import json, re, sys

# tone marks: index 0=ngang, 1=huyền, 2=sắc, 3=hỏi, 4=ngã, 5=nặng
TONE_MARKS = {
    'a': ['a', 'à', 'á', 'ả', 'ã', 'ạ'],
    'ă': ['ă', 'ằ', 'ắ', 'ẳ', 'ẵ', 'ặ'],
    'â': ['â', 'ầ', 'ấ', 'ẩ', 'ẫ', 'ậ'],
    'e': ['e', 'è', 'é', 'ẻ', 'ẽ', 'ẹ'],
    'ê': ['ê', 'ề', 'ế', 'ể', 'ễ', 'ệ'],
    'i': ['i', 'ì', 'í', 'ỉ', 'ĩ', 'ị'],
    'o': ['o', 'ò', 'ó', 'ỏ', 'õ', 'ọ'],
    'ô': ['ô', 'ồ', 'ố', 'ổ', 'ỗ', 'ộ'],
    'ơ': ['ơ', 'ờ', 'ớ', 'ở', 'ỡ', 'ợ'],
    'u': ['u', 'ù', 'ú', 'ủ', 'ũ', 'ụ'],
    'ư': ['ư', 'ừ', 'ứ', 'ử', 'ữ', 'ự'],
    'y': ['y', 'ỳ', 'ý', 'ỷ', 'ỹ', 'ỵ'],
}

def apply_tone(spelling: str, mark_pos: int, tone: int) -> str:
    """Put tone `tone` on vowel letter at index mark_pos of spelling."""
    if tone == 0:
        return spelling
    ch = spelling[mark_pos]
    assert ch in TONE_MARKS, (spelling, mark_pos, ch)
    return spelling[:mark_pos] + TONE_MARKS[ch][tone] + spelling[mark_pos+1:]

# Nucleus family: (open_spelling, closed_spelling, mark_pos_open, mark_pos_closed, codas)
# mark_pos = index of the vowel letter carrying the tone mark.
# codas list includes '' for open syllable (spelling = open_spelling).
NUCLEI = [
    # monophthongs
    ('a',  'a',  0, 0, ['', 'c', 'ch', 'm', 'n', 'ng', 'nh', 'p', 't']),
    ('ă',  'ă',  0, 0, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    ('â',  'â',  0, 0, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    ('e',  'e',  0, 0, ['', 'c', 'ch', 'm', 'n', 'ng', 'nh', 'p', 't']),
    ('ê',  'ê',  0, 0, ['', 'c', 'ch', 'm', 'n', 'ng', 'nh', 'p', 't']),
    ('i',  'i',  0, 0, ['', 'c', 'ch', 'm', 'n', 'ng', 'nh', 'p', 't']),
    ('o',  'o',  0, 0, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    ('ô',  'ô',  0, 0, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    ('ơ',  'ơ',  0, 0, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    ('u',  'u',  0, 0, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    ('ư',  'ư',  0, 0, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    # ia / iê — tone mark on 'i' when open ('kìa','mía'), on 'ê' when closed;
    # after 'gi' the 'i' belongs to the onset, mark falls on 'a' ('già').
    ('ia', 'iê', 0, 1, ['', 'c', 'ch', 'm', 'n', 'ng', 'nh', 'p', 't']),
    # ua / uô — mark on 'u' when open ('của','mùa'), on 'ô' when closed;
    # after 'qu' the 'u' belongs to the onset, mark falls on 'a' ('quả').
    ('ua', 'uô', 0, 1, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    # ưa / ươ — mark on 'ư' when open ('mưa','nửa'), on 'ơ' when closed.
    ('ưa', 'ươ', 0, 1, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    # oa / oe / oă — 'oa' mark on 'a'; 'oe' mark on 'o' when open ('khỏe',
    # 'xòe'), on 'e' when closed ('khoét'); both open spellings accepted.
    ('oa', 'oa', 1, 1, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    ('oe', 'oe', 0, 1, ['', 'c', 'm', 'n', 'ng', 'p', 't']),
    ('oă', 'oă', 1, 1, ['c', 'm', 'n', 'ng', 'p', 't']),
    # y / yê (after qu: quy, quyên, quyết, quỳnh)
    ('y',  'yê', 0, 1, ['', 'c', 'm', 'n', 'ng', 'nh', 'p', 't']),
    # uy / uynh (huỳnh, quỳnh) — mark on 'y'
    ('uy', 'uy', 1, 1, ['', 'nh']),
    # uy / uyê (nguyễn, tuyển, khuyến, chuyển, tuyệt) — mark on 'ê' closed
    ('uy', 'uyê', 1, 2, ['c', 'm', 'n', 'ng', 'p', 't']),
    # uê (+ch: nguệch, huếch, khuếch)
    ('uê', 'uê', 1, 1, ['', 'ch']),
    # diphthongs (no coda)
    ('ai', 'ai', 0, 0, ['']),
    ('ao', 'ao', 0, 0, ['']),
    ('au', 'au', 0, 0, ['']),
    ('âu', 'âu', 0, 0, ['']),
    ('ay', 'ay', 0, 0, ['']),
    ('ây', 'ây', 0, 0, ['']),
    ('eo', 'eo', 0, 0, ['']),
    ('êu', 'êu', 0, 0, ['']),
    ('iu', 'iu', 0, 0, ['']),
    ('oi', 'oi', 0, 0, ['']),
    ('ôi', 'ôi', 0, 0, ['']),
    ('ơi', 'ơi', 0, 0, ['']),
    ('ui', 'ui', 0, 0, ['']),
    ('ưi', 'ưi', 0, 0, ['']),
    ('ưu', 'ưu', 0, 0, ['']),
    ('uôi', 'uôi', 1, 1, ['']),
    ('ươi', 'ươi', 1, 1, ['']),
    ('oai', 'oai', 1, 1, ['']),
    ('oao', 'oao', 1, 1, ['']),
    ('oay', 'oay', 1, 1, ['']),
    ('uây', 'uây', 1, 1, ['']),
    ('iêu', 'iêu', 1, 1, ['']),
    ('yêu', 'yêu', 1, 1, ['']),
    ('ươu', 'ươu', 1, 1, ['']),
    ('uya', 'uya', 2, 2, ['']),
]

ONSETS = ['', 'b', 'c', 'ch', 'd', 'đ', 'g', 'gh', 'gi', 'h', 'k', 'kh',
          'l', 'm', 'n', 'ng', 'ngh', 'nh', 'p', 'ph', 'qu', 'r', 's',
          't', 'th', 'tr', 'v', 'x']

FRONT = ('e', 'ê', 'i', 'ia', 'iê', 'iêu', 'y', 'yê')  # nuclei starting with front vowel

def nucleus_starts(nuc_open: str) -> str:
    return nuc_open

def valid_onset_nucleus(onset: str, nuc_open: str, nuc_closed: str) -> bool:
    first = nuc_open[0]
    if onset == 'c':
        # c not before front vowels (k covers those); c + ia/iê? no ('kia')
        if nuc_open in FRONT or nuc_open in ('ia', 'iê', 'iêu'):
            return False
    if onset == 'k':
        if nuc_open not in FRONT and nuc_open not in ('ia', 'iê', 'iêu'):
            return False
    if onset in ('gh', 'ngh'):
        if nuc_open not in FRONT and nuc_open not in ('ia', 'iê', 'iêu'):
            return False
    if onset in ('g', 'ng'):
        # g/ng not before e/ê/i (gh/ngh cover those) — EXCEPT g + pure 'i':
        # 'gì','gìn' are spelled g+ì, not 'giì' (gi+i would double the i).
        if nuc_open in ('e', 'ê'):
            return False
        if nuc_open == 'i' and onset == 'ng':
            return False
        if onset == 'ng' and nuc_open in ('ia', 'iê', 'iêu'):
            return False
    if onset == 'gi':
        # gi + i/ia/iê/iêu would double the i ('giì','giia'); those words
        # are spelled with onset g instead ('gì','gia','giềng').
        if nuc_open in ('i', 'ia', 'iê', 'iêu'):
            return False
    if onset == 'qu':
        if nuc_open in ('u', 'ư', 'ia', 'iê', 'ua', 'uô', 'ưa', 'ươ', 'oă',
                        'uê', 'oe', 'iu', 'ui', 'ưi', 'ưu', 'uôi', 'ươi', 'oai', 'oao',
                        'oay', 'uây', 'iêu', 'yêu', 'ươu', 'uya', 'oa'):
            return False
    if onset == 'gi':
        if nuc_open in ('y', 'yê'):
            return False
    return True

def gen_syllables():
    out = set()
    for onset in ONSETS:
        for (o_sp, c_sp, mp_o, mp_c, codas) in NUCLEI:
            if not valid_onset_nucleus(onset, o_sp, c_sp):
                continue
            for coda in codas:
                if coda == '':
                    base, mp = o_sp, mp_o
                else:
                    base, mp = c_sp + coda, mp_c
                # onset-specific mark shifts
                if o_sp == 'ia' and onset == 'gi' and coda == '':
                    mp = 1  # 'già' not 'gìa'
                if o_sp == 'ua' and onset == 'qu' and coda == '':
                    mp = 1  # 'quả' not 'quả' on u
                # after 'qu', u-initial nuclei share the onset's 'u':
                # 'qu'+'ua'->'qua', 'qu'+'uô'->'quốc', 'qu'+'uy'->'quý',
                # 'qu'+'uynh'->'quỳnh', 'qu'+'uyê'->'quyên'
                if onset == 'qu' and o_sp in ('ua', 'uy') and base.startswith('u'):
                    base = base[1:]
                    mp -= 1
                for tone in range(6):
                    out.add(onset + apply_tone(base, mp, tone))
                    # 'oe' open accepts both mark positions ('khỏe'/'khoẻ')
                    if o_sp == 'oe' and coda == '' and mp == 0:
                        out.add(onset + apply_tone(base, 1, tone))
    return sorted(out)

if __name__ == '__main__':
    syls = gen_syllables()
    print(len(syls))
    print(syls[:40])
    json.dump(syls, open('/tmp/syllables.json', 'w'), ensure_ascii=False)

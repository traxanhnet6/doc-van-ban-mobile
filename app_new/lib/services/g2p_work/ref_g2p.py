# -*- coding: utf-8 -*-
"""Reference Python G2P mirroring the planned Dart implementation:
dict lookup (VI syllables, EN words) + rule fallback + letter spelling.
Used to measure match vs live sea-g2p before porting to Dart."""
import json, re, sys
sys.path.insert(0, '.')

VI = json.load(open('/tmp/syll_dict_carrier.json'))
EN = json.load(open('/tmp/en_dict.json'))
ONSET_BASE = json.load(open('/tmp/onset_base.json'))
GLIDE = {k: set(v) for k, v in json.load(open('/tmp/glide_rhymes.json')).items()}
RHYME = {(k.split('|')[0], int(k.split('|')[1])): v
         for k, v in json.load(open('/tmp/rhyme_map.json')).items()}

# union glide set (used for onsets whose fitted set lacks a rhyme)
GLIDE_UNION = set()
for s in GLIDE.values():
    GLIDE_UNION |= s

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
_TONE_IDX = {}
_STRIP = {}
for _v, _marks in TONE_MARKS.items():
    for _i, _m in enumerate(_marks):
        _TONE_IDX[_m] = _i
    for _m in _marks[1:]:
        _STRIP[_m] = _v

ONSETS = ['', 'b', 'c', 'ch', 'd', 'đ', 'g', 'gh', 'gi', 'h', 'k', 'kh',
          'l', 'm', 'n', 'ng', 'ngh', 'nh', 'p', 'ph', 'qu', 'r', 's',
          't', 'th', 'tr', 'v', 'x']

LETTER_NAMES = {
    'a': 'ˈeɪ', 'b': 'bˈiː', 'c': 'sˈiː', 'd': 'dˈiː', 'e': 'ˈiː',
    'f': 'ˈɛf', 'g': 'dʒˈiː', 'h': 'ˈeɪtʃ', 'i': 'ˈaɪ', 'j': 'dʒˈeɪ',
    'k': 'kˈeɪ', 'l': 'ˈɛl', 'm': 'ˈɛm', 'n': 'ˈɛn', 'o': 'ˈoʊ',
    'p': 'pˈiː', 'q': 'kjˈuː', 'r': 'ˈɑːɹ', 's': 'ˈɛs', 't': 'tˈiː',
    'u': 'jˈuː', 'v': 'vˈiː', 'w': 'ˈdʌbəljuː', 'x': 'ˈɛks',
    'y': 'wˈaɪ', 'z': 'zˈiː',
}

def decompose(syl):
    for onset in sorted(ONSETS, key=len, reverse=True):
        if syl.startswith(onset):
            rest = syl[len(onset):]
            if not rest:
                return None
            base = ''.join(_STRIP.get(ch, ch) for ch in rest)
            tones = [_TONE_IDX[ch] for ch in rest
                     if ch in _TONE_IDX and _TONE_IDX[ch] > 0]
            if len(tones) > 1:
                return None
            return (onset, base, tones[0] if tones else 0)
    return None

def rule_syllable(syl):
    """Rule fallback for one Vietnamese syllable -> IPA or None."""
    dec = decompose(syl)
    if dec is None:
        return None
    onset, rhyme, tone = dec
    core = RHYME.get((rhyme, tone))
    if core is None:
        return None
    # onset IPA
    if onset == 'g' and rhyme[:1] == 'i':
        op = 'z'
    elif onset == 'qu' and rhyme[:1] == 'ô':
        op = 'k'
    else:
        op = ONSET_BASE.get(onset)
        if op is None:
            return None
        if rhyme in GLIDE.get(onset, GLIDE_UNION):
            op = op + 'w'
    return op + 'ˈ' + core

def spell_letters(token):
    """English letter-name spelling for acronyms/unknown latin tokens.
    Concatenated WITHOUT spaces; non-final letters take secondary stress
    (same position as the primary stress in the bare name), the last letter
    takes primary stress. 'w' is special: 'double-u' has two syllables."""
    parts = []
    for i, ch in enumerate(token):
        name = LETTER_NAMES.get(ch)
        if name is None:
            return None
        if ch == 'w':
            name = 'dˌʌbəljˌuː' if i < len(token) - 1 else 'dˈʌbəljˌuː'
        elif i < len(token) - 1:
            name = name.replace('ˈ', 'ˌ', 1)
        parts.append(name)
    return ''.join(parts)

VI_WORD = re.compile(r"^[a-zàáảãạăắằẳẵặâấầẩẫậèéẻẽẹêếềểễệìíỉĩịòóỏõọôốồổỗộơớờởỡợùúủũụưứừửữựỳýỷỹỵđ']+$")
EN_WORD = re.compile(r"^[a-z']+$")

def phonemize_word(w):
    """One normalized token -> IPA string (may contain spaces for letters)."""
    if w in VI:
        return VI[w]
    if w in EN:
        return EN[w]
    if VI_WORD.match(w):
        r = rule_syllable(w)
        if r is not None:
            return r
        # No Vietnamese reading: a pure-ASCII token is English -> letter
        # spelling ('http', 'xyz' when not in the EN dict). A token with
        # Vietnamese diacritics falls through as raw letters.
        if EN_WORD.match(w):
            return spell_letters(w) or w
        return w
    if EN_WORD.match(w):
        # latin token, not a vietnamese syllable: letter spelling
        return spell_letters(w) or w
    return w

TOKEN_RE = re.compile(r"<en>.*?</en>|[^ \t]+")

def phonemize_normalized(text):
    """Normalized text (from sea-g2p Normalizer) -> IPA string."""
    out = ''
    for tok in TOKEN_RE.findall(text):
        if tok.startswith('<en>'):
            inner = tok[4:-5]
            pieces = [phonemize_word(w) for w in inner.split()]
            ph = ' '.join(p for p in pieces if p)
        elif tok and all(c in ',.!?;:…"”\'’‘`´()[]{}' for c in tok):
            # pure punctuation token: attach to previous
            if out:
                out += tok
            else:
                out += tok
            continue
        else:
            # word possibly with trailing punctuation, e.g. 'chào,'
            m = re.match(r"^(.*?)([,.!?;:…]+)$", tok)
            if m:
                core, punct = m.group(1), m.group(2)
                ph = phonemize_word(core)
                ph = ph + punct
            else:
                ph = phonemize_word(tok)
        if not ph:
            continue
        if not out:
            out = ph
        elif ph[0] in ',.!?;:…':
            out += ph
        else:
            out += ' ' + ph
    return out

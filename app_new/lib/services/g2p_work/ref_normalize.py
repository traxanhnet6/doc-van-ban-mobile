# -*- coding: utf-8 -*-
"""Reference Python normalizer mirroring the planned Dart implementation.
Measured against sea-g2p Normalizer; the Dart port is a line-by-line
translation of this file."""
import re

DIGITS = ['không', 'một', 'hai', 'ba', 'bốn', 'năm', 'sáu', 'bảy', 'tám', 'chín']

LETTER_NAMES = {
    'a': 'a', 'b': 'bê', 'c': 'xê', 'd': 'đê', 'e': 'e', 'f': 'ép',
    'g': 'gờ', 'h': 'hát', 'i': 'i', 'j': 'giây', 'k': 'ca', 'l': 'lờ',
    'm': 'mờ', 'n': 'nờ', 'o': 'ô', 'p': 'phê', 'q': 'qui', 'r': 'rờ',
    's': 'ét', 't': 'tê', 'u': 'u', 'v': 'vê', 'w': 'vê kép', 'x': 'ích',
    'y': 'y', 'z': 'dét', 'đ': 'đê',
}

ABBREV = {
    'TP.HCM': 'thành phố hồ chí minh', 'TP': 'thành phố',
    'HCM': 'hồ chí minh', 'HN': 'hà nội', 'UBND': 'uỷ ban nhân dân',
    'HĐND': 'hội đồng nhân dân', 'TW': 'trung ương', 'VN': 'việt nam',
    'CSGT': 'cảnh sát giao thông', 'BV': 'bệnh viện',
    'THPT': 'trung học phổ thông', 'THCS': 'trung học cơ sở',
    'ĐH': 'đại học', 'NXB': 'nhà xuất bản',
    'CMND': 'chứng minh nhân dân', 'CCCD': 'căn cước công dân',
    'GPLX': 'giấy phép lái xe', 'BHYT': 'bảo hiểm y tế',
    'BHXH': 'bảo hiểm xã hội', 'TAND': 'tòa án nhân dân',
    'VKSND': 'viện kiểm sát nhân dân', 'BQP': 'bộ quốc phòng',
    'BTC': 'ban tổ chức',
}

BRANDS = {
    'vietcombank': 'việt com bank',
    'viettel': 'việt theo',
}

UNITS = {
    'kg': 'ki lô gam', 'km': 'ki lô mét', 'm': 'mét', 'cm': 'xen ti mét',
    'mm': 'mi li mét', 'g': 'gam', 'mg': 'mi li gam', 'l': 'lít',
    'ml': 'mi li lít', 'ha': 'héc ta', 'm2': 'mét vuông', 'm3': 'mét khối',
    'm²': 'mét bình phương', 'cm2': 'xen ti mét vuông',
    'cm²': 'xen ti mét bình phương', 'km/h': 'ki lô mét trên giờ',
    'm/s': 'mét trên giây', 'kwh': 'ki lô oát giờ', 'kw': 'ki lô oát',
    'mw': 'mê ga oát', 'gw': 'gi ga oát', 'hz': 'héc', 'khz': 'ki lô héc',
    'mhz': 'mê ga héc', 'ghz': 'gi ga héc', 'gb': 'gigabyte',
    'mb': 'megabyte', 'tb': 'terabyte', 'kb': 'kilobyte', 'w': 'oát',
}

UNIT_TRIGGERS = set(UNITS.keys()) | {'đ', '$', '€', '¥', '£', '%', 'vnd',
                                     'usd', 'eur', 'w'}

SYMBOLS = {
    '%': 'phần trăm', '@': 'a còng', '#': 'thăng', '&': 'và', '*': 'sao',
    '=': 'bằng', '+': 'cộng', '<': 'nhỏ hơn', '>': 'lớn hơn', '/': 'trên',
    '~': 'khoảng', '°': 'độ', '©': 'bản quyền', '×': 'nhân', '÷': 'chia',
}

# characters dropped outright by the normalizer
DROP = set('—–_\\|`‰§®™′″“”‘’"')

ROMAN_KEYWORDS = {'chương', 'phần', 'tập', 'quyển', 'mục', 'bài', 'kỳ',
                  'vòng', 'lớp', 'khóa', 'số', 'lần', 'hạng', 'đợt', 'kỷ',
                  'thế kỷ'}


def _read_tens_units(t, u):
    if t == 1:
        s = 'mười'
        if u == 5:
            s += ' lăm'
        elif u:
            s += ' ' + DIGITS[u]
        return s
    s = DIGITS[t] + ' mươi'
    if u == 1:
        s += ' mốt'
    elif u == 5:
        s += ' lăm'
    elif u:
        s += ' ' + DIGITS[u]
    return s


def _read_group(n, leading):
    """Read a 3-digit group. Non-leading zero-hundreds groups get 'không trăm'.
    'lẻ' appears only when hundreds > 0 and tens == 0."""
    if n == 0:
        return ''
    h, t, u = n // 100, (n // 10) % 10, n % 10
    if h == 0 and not leading:
        if t == 0:
            return 'không trăm lẻ ' + DIGITS[u] if u else 'không trăm'
        return 'không trăm ' + _read_tens_units(t, u)
    if h == 0:
        if t == 0:
            return DIGITS[u]
        return _read_tens_units(t, u)
    parts = [DIGITS[h] + ' trăm']
    if t == 0:
        if u:
            parts.append('lẻ ' + DIGITS[u])
    else:
        parts.append(_read_tens_units(t, u))
    return ' '.join(parts)


def _scale(p):
    if p == 0:
        return ''
    if p < 3:
        return ['', 'nghìn', 'triệu'][p]
    cycles, rem = p // 3, p % 3
    pre = 'nghìn ' if rem == 1 else 'triệu ' if rem == 2 else ''
    return pre + 'tỷ' + (' tỷ' * (cycles - 1) if cycles > 1 else '')


def read_integer(n):
    """Read an integer (0 <= n < 10**18) in Vietnamese."""
    if n == 0:
        return 'không'
    groups = []
    while n > 0:
        groups.append(n % 1000)
        n //= 1000
    parts = []
    for i in range(len(groups) - 1, -1, -1):
        g = _read_group(groups[i], i == len(groups) - 1)
        if not g:
            continue
        sc = _scale(i)
        parts.append(g + (' ' + sc if sc else ''))
    return ' '.join(parts)


def read_digits(s):
    return ' '.join(DIGITS[int(c)] for c in s)


def read_frac_digits(s):
    """Fractional digit string: strip trailing zeros; 5 -> 'lăm' iff last
    digit and previous digit is non-zero."""
    s = s.rstrip('0')
    if not s:
        return None
    out = []
    for i, c in enumerate(s):
        if c == '5' and i == len(s) - 1 and i > 0 and s[i - 1] != '0':
            out.append('lăm')
        else:
            out.append(DIGITS[int(c)])
    return ' '.join(out)


def _parse_int_part(s):
    """Integer part of a decimal: strip leading zeros; all-zero -> 'không' * len."""
    t = s.lstrip('0')
    if t == '':
        return ' '.join(['không'] * len(s))
    return read_integer(int(t))


def read_number_token(tok):
    """Read a pure number token (digits, '.', ',') -> words or None."""
    if not re.fullmatch(r'[0-9][0-9.,]*', tok):
        return None
    if '.' not in tok and ',' not in tok:
        # bare integer
        if len(tok) > 1 and tok.startswith('0'):
            return read_digits(tok)
        n = int(tok)
        if len(tok) >= 7:
            return read_digits(tok)
        return read_integer(n)
    # has separators: whole token is a grouped integer (1.000.000, 12.345.678,
    # 1,234,567) when every group after the first has exactly 3 digits.
    if re.fullmatch(r'\d{1,3}([.,]\d{3}){2,}', tok):
        digits_only = tok.replace('.', '').replace(',', '')
        if set(digits_only) == {'0'}:
            return read_digits(digits_only)
        vals = [int(g) for g in re.split(r'[.,]', tok)]
        parts = []
        ng = len(vals)
        for i, v in enumerate(vals):
            g = _read_group(v, i == 0)
            if not g:
                continue
            sc = _scale(ng - 1 - i)
            parts.append(g + (' ' + sc if sc else ''))
        return ' '.join(parts)
    # find last separator
    last_dot = tok.rfind('.')
    last_comma = tok.rfind(',')
    last = max(last_dot, last_comma)
    int_part, frac_part = tok[:last], tok[last + 1:]
    sep = tok[last]
    # integer part may itself contain separators -> grouped reading
    int_groups = re.split(r'[.,]', int_part)
    int_grouped = None
    if len(int_groups) > 1 and all(len(g) == 3 for g in int_groups[1:]) \
            and 1 <= len(int_groups[0]) <= 3:
        # grouped thousands (dot or comma), with the 0.000 exception
        if set(int_groups[0]) == {'0'}:
            return read_digits(tok.replace('.', '').replace(',', ''))
        vals = [int(g) for g in int_groups]
        parts = []
        ng = len(vals)
        for i, v in enumerate(vals):
            g = _read_group(v, i == 0)
            if not g:
                continue
            sc = _scale(ng - 1 - i)
            parts.append(g + (' ' + sc if sc else ''))
        int_grouped = ' '.join(parts)
    if sep == ',' and len(int_groups) == 1 and ',' not in int_part:
        # single comma: 2-part number
        if set(frac_part) == {'0'}:
            return _parse_int_part(int_part) if int_part else 'không'
        frac = read_frac_digits(frac_part)
        base = _parse_int_part(int_part) if int_part else 'không'
        return base + ' phẩy ' + frac if frac else base
    if sep == '.' and len(int_groups) == 1 and '.' not in int_part:
        # single dot: decimal or thousands
        if len(frac_part) == 3 and set(int_part) != {'0'}:
            # thousands: 1.000 -> 'một nghìn'
            return read_integer(int(int_part) * 1000 + int(frac_part))
        if set(frac_part) == {'0'} and set(int_part) == {'0'}:
            return read_digits(tok.replace('.', ''))
        frac = read_frac_digits(frac_part)
        base = _parse_int_part(int_part) if int_part else 'không'
        return base + ' chấm ' + frac if frac else base
    # mixed separators or multi-group int part
    if int_grouped is not None:
        frac = read_frac_digits(frac_part)
        if frac is None:
            return int_grouped
        word = 'phẩy' if sep == ',' else 'chấm'
        return int_grouped + ' ' + word + ' ' + frac
    # fallback: treat as decimal on last separator
    frac = read_frac_digits(frac_part)
    base = _parse_int_part(int_part) if int_part else 'không'
    word = 'phẩy' if sep == ',' else 'chấm'
    return base + ' ' + word + ' ' + frac if frac else base


def _is_date(d, m, y):
    return 1 <= d <= 31 and 1 <= m <= 12 and 1000 <= y <= 2999


def _expand_token(tok, prev_lower, prev_orig):
    """Expand one whitespace token -> normalized words (may contain spaces)."""
    # --- abbreviation (case-insensitive key) ---
    up = tok.upper()
    if up in ABBREV:
        return ABBREV[up]
    low = tok.lower()
    if low in BRANDS:
        return BRANDS[low]
    # --- ordinal: thứ/hạng + 1 -> nhất (must precede the pure-number branch) ---
    if tok == '1' and prev_lower in ('thứ', 'hạng'):
        return 'nhất'
    # --- version token v1.2.3 -> <en>v</en> một chấm hai chấm ba ---
    m = re.fullmatch(r'([A-Za-z])(\d+(?:\.\d+)+)', tok)
    if m:
        parts = m.group(2).split('.')
        return '<en>' + m.group(1).lower() + '</en> ' + \
            ' chấm '.join(read_integer(int(p)) for p in parts)
    # --- letter-dot abbreviations e.g. / i.e. -> 'e, gờ' ---
    if re.fullmatch(r'(?:[A-Za-z]\.)+[A-Za-z]', tok):
        letters = [c for c in tok if c.isalpha()]
        return ', '.join(LETTER_NAMES.get(c.lower(), c.lower()) for c in letters)
    # --- leading currency symbol $100 -> 'một trăm <en>u s d</en>' ---
    if len(tok) > 1 and tok[0] in '$€¥£' and tok[1].isdigit():
        cur = {'$': '<en>u s d</en>', '€': 'euro', '¥': 'yên', '£': 'pound'}[tok[0]]
        rest = _expand_token(tok[1:], prev_lower, prev_orig)
        return f'{rest} {cur}'
    # --- leading symbol #1 / ~5 -> 'thăng một' / 'khoảng năm' ---
    if len(tok) > 1 and tok[0] in SYMBOLS:
        return SYMBOLS[tok[0]] + ' ' + _expand_token(tok[1:], prev_lower, prev_orig)
    # --- trailing percent run 5%% -> 'năm phần trăm phần trăm' ---
    m = re.fullmatch(r'([0-9][0-9.,]*)%+', tok)
    if m:
        n = len(tok) - len(m.group(1))
        base = _expand_token(m.group(1), prev_lower, prev_orig)
        return (base + ' phần trăm' * n) if base else tok.lower()
    # --- URL / email ---
    if '@' in tok or tok.startswith('www.') or tok.startswith('http'):
        return _expand_url_email(tok)
    # --- dates D/M/YYYY, YYYY-MM-DD ---
    # Context rules (probed): the expansion drops its leading 'ngày' when the
    # previous word already is 'ngày'; it drops the 'năm' before the year when
    # the month itself reads 'năm' (month 5) — '5/2026' -> 'tháng năm 2026',
    # never 'tháng năm năm 2026'. Plain words are NOT deduped ('tháng 5 năm
    # 2026' keeps 'năm năm').
    m = re.fullmatch(r'(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4})', tok)
    if m:
        d, mo, y = int(m.group(1)), int(m.group(2)), int(m.group(3))
        if _is_date(d, mo, y):
            year = f' năm {read_integer(y)}' if mo != 5 else f' {read_integer(y)}'
            day = '' if prev_lower == 'ngày' else 'ngày '
            return f'{day}{read_integer(d)} tháng {read_integer(mo)}{year}'
    m = re.fullmatch(r'(\d{4})-(\d{1,2})-(\d{1,2})', tok)
    if m:
        y, mo, d = int(m.group(1)), int(m.group(2)), int(m.group(3))
        if _is_date(d, mo, y):
            year = f' năm {read_integer(y)}' if mo != 5 else f' {read_integer(y)}'
            day = '' if prev_lower == 'ngày' else 'ngày '
            return f'{day}{read_integer(d)} tháng {read_integer(mo)}{year}'
    # --- month/year M/YYYY or M.YYYY ---
    m = re.fullmatch(r'(\d{1,2})[/\.](\d{4})', tok)
    if m and 1 <= int(m.group(1)) <= 12:
        mo, y = int(m.group(1)), int(m.group(2))
        year = f' năm {read_integer(y)}' if mo != 5 else f' {read_integer(y)}'
        mon = '' if prev_lower == 'tháng' else 'tháng '
        return f'{mon}{read_integer(mo)}{year}'
    # --- time H:MM(:SS) ---
    m = re.fullmatch(r'(\d{1,2}):(\d{2})(?::(\d{2}))?', tok)
    if m:
        h, mi = int(m.group(1)), int(m.group(2))
        ss = m.group(3)
        if mi <= 59:
            if h <= 23:
                s = f'{read_integer(h)} giờ {read_integer(mi)} phút'
                if ss is not None:
                    s += f' {read_integer(int(ss))} giây'
                return s
            # H >= 24: duration MM:SS
            s = f'{read_integer(h)} phút {read_integer(mi)} giây'
            return s
        # invalid minutes -> ratio below
    # --- NhMM(pSS)? ---
    m = re.fullmatch(r'(\d{1,2})[hH](\d{1,2})?(?:[pP](\d{1,2})?)?', tok)
    if m:
        h = int(m.group(1))
        s = f'{read_integer(h)} giờ'
        if m.group(2) is not None:
            s += f' {read_integer(int(m.group(2)))} phút'
        if m.group(3) is not None:
            s += f' {read_integer(int(m.group(3)))} giây'
        return s
    # --- number with attached unit/currency ---
    # Case guard: an UPPERCASE single letter G/M/L is a letter name, not a
    # unit ('5G' -> 'năm gờ', but '10W' -> 'mười oát' — W is watt).
    m = re.fullmatch(r'([0-9][0-9.,]*)(%|°C|℃|°|đ|\$|€|¥|£|km/h|m/s|kwh|kw|mw|gw|hz|khz|mhz|ghz|gb|mb|tb|kb|kg|km|cm|mm|mg|ml|ha|m2|m3|m²|cm2|cm²|g|m|l|w|eur|usd|vnd)', tok, re.IGNORECASE)
    if m and m.group(2) not in ('G', 'M', 'L'):
        num, unit = m.group(1), m.group(2).lower()
        if unit == '°':
            uw = 'độ'
        elif unit == 'eur':
            uw = 'euro'
        elif unit == 'usd':
            uw = '<en>u s d</en>'
        elif unit == 'vnd':
            uw = 'việt nam đồng'
        elif unit == 'đ':
            uw = 'đồng'
        elif unit == '$':
            uw = '<en>u s d</en>'
        elif unit == '€':
            uw = 'euro'
        elif unit == '¥':
            uw = 'yên'
        elif unit == '£':
            uw = 'pound'
        elif unit == '%':
            uw = 'phần trăm'
        elif unit in ('°c', '℃'):
            uw = 'độ xê'
        else:
            uw = UNITS.get(unit)
        if uw:
            numw = _read_number_with_unit(num)
            return f'{numw} {uw}' if numw else tok.lower()
    # --- fraction a/b, ratio a:b ---
    m = re.fullmatch(r'(\d+)[/](\d+)', tok)
    if m:
        return f'{read_integer(int(m.group(1)))} trên {read_integer(int(m.group(2)))}'
    m = re.fullmatch(r'(\d+):(\d+)', tok)
    if m:
        return f'{read_integer(int(m.group(1)))} trên {read_integer(int(m.group(2)))}'
    # --- range a-b / a–b / a—b ---
    m = re.fullmatch(r'(\d+)[\-–—](\d+)', tok)
    if m:
        return f'{_read_number_token_or_digits(m.group(1))} đến {_read_number_token_or_digits(m.group(2))}'
    # --- sign ---
    if tok.startswith('-') and len(tok) > 1 and tok[1].isdigit():
        # minus dropped before comma-decimals (sea-g2p quirk)
        if re.fullmatch(r'-\d+,\d+', tok):
            return _expand_token(tok[1:], prev_lower, prev_orig)
        return 'âm ' + _expand_token(tok[1:], prev_lower, prev_orig)
    if tok.startswith('+') and len(tok) > 1 and tok[1].isdigit():
        return 'cộng ' + _expand_token(tok[1:], prev_lower, prev_orig)
    # --- operators inside a token: 1+1=2, 2x3, a=b, a/b, x=5 ---
    if (re.search(r'[+×÷^=<>/~]', tok) or re.search(r'\dx\d', tok, re.IGNORECASE)) \
            and re.fullmatch(r'[A-Za-zÀ-ỹĐđ0-9+×÷^=<>/~]+', tok):
        return _expand_operators(tok)
    # --- YYYY/MM/DD (not a date) -> ratio chain ---
    m = re.fullmatch(r'(\d{4})[/](\d{1,2})[/](\d{1,2})', tok)
    if m:
        return ' trên '.join(read_integer(int(g)) for g in m.groups())
    # --- pure number ---
    r = read_number_token(tok)
    if r is not None:
        # unit trigger for long bare numbers: next token is checked by caller
        return r
    # --- alphanumeric: letter/digit runs ---
    if re.search(r'[0-9]', tok) and re.search(r'[A-Za-zÀ-ỹĐđ]', tok):
        return _expand_alnum(tok)
    # --- units / currency as standalone words ---
    if low in UNITS:
        return UNITS[low]
    if low == 'usd':
        return '<en>u s d</en>'
    if low == 'vnd':
        return 'việt nam đồng'
    if low == 'eur':
        return 'euro'
    if low == 'đồng':
        return 'đồng'
    # --- single letter ---
    if len(tok) == 1 and tok.lower() in LETTER_NAMES:
        return LETTER_NAMES[tok.lower()]
    # --- roman numeral after keyword / capitalized name ---
    if re.fullmatch(r'[IVXLCDM]+', tok):
        if prev_lower in ROMAN_KEYWORDS or (prev_orig and prev_orig[0].isupper() and len(prev_orig) > 1):
            v = _roman_value(tok)
            if v:
                return read_integer(v)
        return tok.lower()
    # --- symbols ---
    if tok in SYMBOLS:
        return SYMBOLS[tok]
    return low


def _read_number_token_or_digits(s):
    r = read_number_token(s)
    return r if r is not None else s


def _read_number_with_unit(num):
    """Number attached to a unit: grouped reading even for 7+ digits."""
    r = read_number_token(num)
    if r is None:
        return None
    # undo digit-by-digit for long bare numbers
    if re.fullmatch(r'[0-9]+', num) and len(num) >= 7:
        return read_integer(int(num))
    return r


def _expand_operators(tok):
    # 'x' is 'nhân' only between digits ('2x3'); a bare 'x' is a letter name.
    tok = re.sub(r'(\d)[xX](\d)', r'\1×\2', tok)
    out = []
    for part in re.split(r'([+×÷^=/<>~])', tok):
        if not part:
            continue
        if part in ('+',):
            out.append('cộng')
        elif part in ('×',):
            out.append('nhân')
        elif part == '÷':
            out.append('chia')
        elif part == '^':
            out.append('mũ')
        elif part == '=':
            out.append('bằng')
        elif part == '/':
            out.append('trên')
        elif part == '<':
            out.append('nhỏ hơn')
        elif part == '>':
            out.append('lớn hơn')
        elif part == '~':
            out.append('khoảng')
        elif part.isdigit():
            out.append(read_number_token(part) or part)
        elif len(part) == 1 and part.lower() in LETTER_NAMES:
            out.append(LETTER_NAMES[part.lower()])
        else:
            out.append(part.lower())
    return ' '.join(out)


def _expand_alnum(tok):
    # split into letter/digit runs
    runs = re.findall(r'[A-Za-zÀ-ỹĐđ]+|[0-9]+', tok)
    out = []
    for i, run in enumerate(runs):
        if run.isdigit():
            # digit run: grouped reading, except after an UPPERCASE multi-letter
            # run ('AB12' -> 'một hai'), with leading zero, or 7+ digits.
            prev = runs[i - 1] if i > 0 else ''
            if len(run) > 1 and run.startswith('0'):
                out.append(read_digits(run))
            elif len(run) >= 7:
                out.append(read_digits(run))
            elif i == 0 or len(prev) == 1 or (prev and prev.islower()):
                out.append(read_integer(int(run)))
            else:
                out.append(read_digits(run))
        else:
            # letter run
            if len(run) == 1:
                out.append(LETTER_NAMES.get(run.lower(), run.lower()))
            elif run.isupper():
                out.append(' '.join(LETTER_NAMES.get(c.lower(), c.lower()) for c in run))
            else:
                out.append(run.lower())
    return ' '.join(out)


def _expand_url_email(tok):
    t = re.sub(r'^https?://', '', tok, flags=re.IGNORECASE)
    if '@' in t:
        local, domain = t.split('@', 1)
        lp = f'<en>{local.lower()}</en>' if len(local) == 1 else local.lower()
        dp = ' dot '.join(domain.lower().split('.'))
        return f'{lp} at {dp}'
    t = t.rstrip('/')
    parts = re.split(r'[./]', t)
    return ' dot '.join(p for p in parts if p)


def _roman_value(s):
    vals = {'I': 1, 'V': 5, 'X': 10, 'L': 50, 'C': 100, 'D': 500, 'M': 1000}
    total, prev = 0, 0
    for ch in reversed(s):
        v = vals[ch]
        total = total - v if v < prev else total + v
        prev = max(prev, v)
    return total if 0 < total < 4000 else None


def _split_camel(text):
    """Split camelCase boundaries (lower->Upper, acronym->Word like XMLHttp).
    Uses str.isupper()/islower() — the old regex ranges [A-ZÀ-Ỹ] wrongly matched
    lowercase accented vowels (á, ờ, ...) as 'uppercase' and split words like
    'tháng' -> 'th áng'."""
    out = []
    for i, c in enumerate(text):
        if c.isupper() and i > 0:
            prev = text[i - 1]
            nxt = text[i + 1] if i + 1 < len(text) else ''
            if prev.islower() or (prev.isupper() and nxt.islower()):
                out.append(' ')
        out.append(c)
    return ''.join(out)


def normalize(text):
    """Normalize text the way sea-g2p does (without punc_norm)."""
    if not text:
        return ''
    # brackets ( ... ) / [ ... ] / { ... } -> ', ...,' (edge commas trimmed later)
    def _bracket(m):
        inner = m.group(1).strip()
        return f', {inner}, ' if inner else ''
    text = re.sub(r'\(([^()]*)\)', _bracket, text)
    text = re.sub(r'\[([^\[\]]*)\]', _bracket, text)
    text = re.sub(r'\{([^{}]*)\}', _bracket, text)
    # camelCase split (only on digit-free tokens: '2kWh'/'3GHz' must stay whole)
    text = re.sub(r'\S+', lambda m: _split_camel(m.group(0))
                  if not any(c.isdigit() for c in m.group(0)) else m.group(0),
                  text)
    # quotes stripped
    text = re.sub(r'[\"“”‘’\']', '', text)
    # drop chars
    text = ''.join(c for c in text if c not in DROP)
    # ellipsis -> '.'
    text = text.replace('...', '.').replace('…', '.')
    # colon / semicolon (not part of time) -> ','
    text = re.sub(r'(?<!\d):(?!\d)', ', ', text)
    text = text.replace(';', ', ')
    # tokenize + expand
    raw_tokens = text.split()
    out_tokens = []
    prev_lower, prev_orig = '', ''
    skip = 0
    for i, tok in enumerate(raw_tokens):
        if skip > 0:
            skip -= 1
            continue
        # --- phone numbers: 090 123 4567 (commas), 1900 1234 / 024 1234567 (none)
        if re.fullmatch(r'0\d{2}', tok) and i + 2 < len(raw_tokens) \
                and re.fullmatch(r'\d{3}', raw_tokens[i + 1]) \
                and re.fullmatch(r'\d{4}', raw_tokens[i + 2]):
            out_tokens.append(read_digits(tok) + ', ' + read_digits(raw_tokens[i + 1])
                              + ', ' + read_digits(raw_tokens[i + 2]))
            prev_lower, prev_orig = raw_tokens[i + 2], raw_tokens[i + 2]
            skip = 2
            continue
        if tok == '1900' and i + 1 < len(raw_tokens) \
                and re.fullmatch(r'\d{4}', raw_tokens[i + 1]):
            out_tokens.append(read_digits(tok) + ' ' + read_digits(raw_tokens[i + 1]))
            prev_lower, prev_orig = raw_tokens[i + 1], raw_tokens[i + 1]
            skip = 1
            continue
        if re.fullmatch(r'0\d{2}', tok) and i + 1 < len(raw_tokens) \
                and re.fullmatch(r'\d{7}', raw_tokens[i + 1]):
            out_tokens.append(read_digits(tok) + ' ' + read_digits(raw_tokens[i + 1]))
            prev_lower, prev_orig = raw_tokens[i + 1], raw_tokens[i + 1]
            skip = 1
            continue
        # separate trailing/leading punctuation that is not part of the token
        lead, core, trail = '', tok, ''
        m = re.match(r'^([,.!?]+)(.*)$', tok)
        if m:
            lead, core = m.group(1), m.group(2)
        m = re.match(r'^(.*?)([,.!?]+)$', core)
        if m and core not in ('',):
            core, trail = m.group(1), m.group(2)
        # strip trailing '.' from abbreviations like 'e.g.' -> keep as-is
        if lead:
            out_tokens.append(lead)
        if core:
            # long bare number + following unit word -> grouped reading
            nxt = raw_tokens[i + 1].lower() if i + 1 < len(raw_tokens) else ''
            exp = _expand_token(core, prev_lower, prev_orig)
            if re.fullmatch(r'[0-9]+', core) and len(core) >= 7 \
                    and nxt in UNIT_TRIGGERS:
                exp = read_integer(int(core))
            out_tokens.append(exp)
            prev_lower, prev_orig = core.lower(), core
        if trail:
            # 'Mr.' / 'Dr.' mid-sentence: '.' becomes ','
            if trail == '.' and core.lower() in ('mr', 'dr', 'mrs', 'ms'):
                trail = ','
            out_tokens.append(trail)
    s = ' '.join(out_tokens)
    # whitespace + punctuation cleanup
    s = re.sub(r'\s+', ' ', s)
    s = re.sub(r'\s+([,.!?])', r'\1', s)
    s = re.sub(r',\s*,', ',', s)
    s = re.sub(r'^,\s*', '', s)
    s = re.sub(r',\s*$', '', s)
    s = re.sub(r'\s+', ' ', s).strip()
    # lowercase (keep <en> tags as-is)
    parts = re.split(r'(<en>.*?</en>)', s)
    s = ''.join(p if p.startswith('<en>') else p.lower() for p in parts)
    return s


def punc_norm(text):
    """Force sentence-final punctuation like sea-g2p punc_norm."""
    if not text or not text.strip():
        return text
    words = text.split()
    s = text.strip()
    if len(words) < 5:
        s = re.sub(r'[,.!?;:…]+$', '', s) + '.'
        return s
    if s[-1] in '.!?':
        return s
    s = re.sub(r'[,.!?;:…]+$', '', s) + '.'
    return s

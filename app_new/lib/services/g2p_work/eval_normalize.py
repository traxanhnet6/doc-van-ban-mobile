# -*- coding: utf-8 -*-
"""Evaluate ref_normalize.normalize against live sea-g2p Normalizer."""
import sys
sys.path.insert(0, '.')
from ref_normalize import normalize as my_norm, punc_norm as my_punc
from sea_g2p import Normalizer, punc_norm as ref_punc

norm = Normalizer(lang='vi')

CASES = [
    # numbers
    "0", "5", "10", "99", "100", "101", "105", "115", "1001", "10040",
    "999999", "1000000", "1234567", "1000000đ", "1234567 kg", "1000000 đồng",
    "007", "01", "1.000", "1.000.000", "12.345.678", "1,234,567", "1,000",
    "2,000", "10,00", "0,000", "12,345", "100,500", "1.000,5", "1.234.567,89",
    "1,5", "1,15", "1,55", "1,05", "1,1255", "3,14159", "1,50", "0.000",
    "007.5", "00.5", "2026.12", "-100", "-1.5", "-1,5", "-2,5", "+84",
    "1.2500", "12.2026", "5/2026", "2/9/1945", "1/1", "31/12", "24/7", "8/3",
    # dates / times
    "25/12/2026", "6/12/2026", "2026-12-06", "2026/12/25", "6:00", "0:00",
    "9:30:45", "24:00", "12:60", "12:5", "1:2", "9h", "9h30", "9h30p15",
    "24h", "9 giờ 30", "tháng 5/2026", "tháng 5 năm 2026",
    # ranges / operators / fractions
    "100-200", "5-3", "2x3", "2×3", "10÷2", "2^3", "1+1=2", "x=5", "a+b",
    "1/2", "3:4",
    # units / currency / percent
    "5kg", "10km", "2m", "50cm", "3mm", "200g", "5mg", "2l", "500ml",
    "1ha", "10m2", "5m3", "3m²", "100km/h", "5m/s", "2kWh", "1MW", "3GHz",
    "2MHz", "16GB", "512MB", "1TB", "1t", "2,5kg", "km2", "5kW", "10W",
    "100Hz", "64KB", "100bps", "100$", "$100", "100 USD", "1000đ", "1000 VND",
    "10EUR", "5¥", "10£", "100%", "5%%",
    # symbols
    "100% giảm giá", "email@example.com", "a #1", "A & B", "5 * 2", "a=b",
    "a+b", "a<b", "a>b", "a/b", "khoảng ~5", "30°", "© 2026", "5×3", "10÷2",
    "a—b", "a–b", "a_b", "a|b", "a\\b", "50‰", "§1", "®", "™",
    # brackets / quotes / colon
    "anh ấy (đang đi) về nhà", "(xin chào)", "anh nói \"xin chào\" rồi đi",
    "hỏi: sao vậy?", "a; b", "chào [bạn] nhé", "{ghi chú} quan trọng",
    # letters / alnum
    "vitamin b", "máu o", "điểm b", "AB12", "A12", "A30", "A123", "A1000",
    "p30", "B21", "A05", "h5n1", "3g", "5G", "mp3", "iphone15", "su30",
    "mig21", "iPhone", "WiFi", "IPhone 15 Pro", "vietcombank", "viettel",
    # abbreviations
    "TP.HCM", "TP Hà Nội", "UBND tỉnh", "HĐND", "TW", "VN", "CSGT", "BV",
    "THPT", "THCS", "ĐH Bách Khoa", "NXB", "CMND", "CCCD", "GPLX", "BHYT",
    "BHXH", "TAND", "VKSND", "BQP", "BTC", "QĐ", "CA", "VTV", "WHO", "UN",
    "UNESCO", "ASEAN", "EU", "GDP", "CPI", "EVN", "FPT", "CN", "T2",
    # ordinals / roman
    "lần thứ 1", "hạng 1", "thứ 2", "ngày 1", "số 1", "câu 1", "bài 1",
    "thế kỷ XXI", "Chương XXI", "Louis XIV", "I", "II", "III", "IV", "V", "X",
    "phần III", "tập 2",
    # urls / emails / misc
    "www.google.com", "a@gmail.com", "v1.2.3", "e.g.", "i.e.", "etc.", "vs.",
    "Mr. Smith", "Dr. An", "0901234567", "090 123 4567", "024 1234567",
    "1900 1234", "5,", "hello world", "Xin chào, tôi là Minh Quân.",
    "Hôm nay trời đẹp quá!", "Bạn có khỏe không?", "Tôi đi làm lúc 7h30 sáng.",
    "Giá là 4.200,5 đồng.", "Anh ấy sinh ngày 25/12/1990.",
    "Cuộc họp lúc 9h30p15 ngày mai.", "Giảm 50% chỉ hôm nay!",
    "Liên hệ 1900 1234 để biết thêm.", "Địa chỉ: 123 đường Lê Lợi, TP.HCM.",
]
total = match = 0
mism = []
for c in CASES:
    ref = norm.normalize(c, punc_norm=True)
    mine = my_punc(my_norm(c))
    total += 1
    if ref == mine:
        match += 1
    else:
        mism.append((c, ref, mine))
print(f'cases: {total}  exact: {match}  rate: {match/total:.4f}')
print()
for c, ref, mine in mism:
    print('IN :', c)
    print('  ref :', ref)
    print('  mine:', mine)
    print()

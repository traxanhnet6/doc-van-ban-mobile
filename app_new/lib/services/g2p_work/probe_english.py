# -*- coding: utf-8 -*-
"""Probe common English words through sea-g2p (isolated = English mode)
to build the small English dictionary for the Dart port."""
import json

EN_WORDS = """the be of and a to in he have it that for they i with as not on she at by
this we you do but from or which one would all will there say who make when can
more if no man out other so what time up go about than into could state only new
year some take come these know see use get like then first any work now may such
give over think most even find day also after way many must look before great
back through long where much should well people down own just because good each
those feel seem how high too place little world very still nation hand old life
tell write become here show house both between need mean call develop under last
right move thing general school never same another begin while number part turn
real leave might want point form off child few small since against ask late home
interest large person end open public follow during present without again hold
govern consider love set help low mother john human art war history party within
grow result open change morning walk reason low win research girl guy early food
before moment himself air teacher force offer enough both across behind see
major happen together leader voice education system program health play watch
student night point page letter mother answer growth town free mean yesterday
activity baby computer type film tree source red nearly organization choose cause
hair look point century evidence window difficult listen soon culture billion
chance brother energy period course summer less realize hundred available plant
likely opportunity term short letter condition choice place single rule daughter
administration south husband floor campaign material population call economy
medical hospital church close thousand risk current fire future wrong involve
defense anyone increase security bank myself certainly west sport board seek
per subject officer private rest behavior deal performance fight throw top
quickly past goal second bed order author fill represent focus foreign drop
plan blood upon agency push nature color recently store reduce sound note fine
near movement page enter share than common poor other natural race concern
series significant similar hot language each usually response dead rise animal
factor decade article shoot east save seven artist away scene stock career
despite central eight thus treatment beyond happy exactly protect approach lie
size dog fund serious occur media ready sign thought list individual simple
quality pressure answer resource identity thousand foreign foreign
hello world google facebook youtube email smartphone iphone windows android
tiktok zalo shopee lazada grab covid corona video online internet website
computer laptop phone tablet camera photo music movie song game app software
bank dollar euro cent price sale shop store market customer service company
mr mrs dr miss professor doctor teacher student school university college
ok okay yes no please thank thanks sorry hello hi bye good morning afternoon
evening night today tomorrow yesterday monday tuesday wednesday thursday friday
saturday sunday january february march april may june july august september
october november december usa america vietnam hanoi saigon chinese japanese
korean english french german russian indian thai
one two three four five six seven eight nine ten eleven twelve thirteen
fourteen fifteen sixteen seventeen eighteen nineteen twenty thirty forty fifty
sixty seventy eighty ninety hundred thousand million billion
red blue green yellow black white orange purple pink brown gray gold silver
big small large little long short high low fast slow new old young hot cold
good bad happy sad beautiful pretty ugly rich poor strong weak easy difficult
right wrong true false open closed full empty heavy light bright dark
eat drink sleep walk run jump swim read write speak listen look see watch
play work study learn teach buy sell pay cost spend save give take bring
come go leave arrive stay live die kill love hate like want need know
think feel understand remember forget begin start finish end continue
""".split()

# dedupe, keep order
seen = set()
words = []
for w in EN_WORDS:
    if w not in seen:
        seen.add(w)
        words.append(w)
print(len(words), 'words')

from sea_g2p import G2P
g = G2P(lang='vi')
out = {}
B = 500
for i in range(0, len(words), B):
    chunk = words[i:i+B]
    res = g.phonemize_batch(chunk, punc_norm=False)
    for w, r in zip(chunk, res):
        out[w] = r
json.dump(out, open('/tmp/en_dict.json', 'w'), ensure_ascii=False)
for w in ['hello','world','google','facebook','youtube','email','covid','iphone','ok','yes','mr','dr','usa','the','computer','tiktok','zalo','shopee']:
    print(w, '->', out.get(w))

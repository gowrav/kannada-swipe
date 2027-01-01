#!/usr/bin/env python3
"""Mixes counted sources (folders from tools/count-text.py) into one model for the keyboard.

Usage: tools/mix-model.py <output folder> <how many words> <how many pairs> <source folder>=<share> ...

Each source's counts are scaled so that it makes up its share of the mix, whatever its
size. Writes kn-words.tsv (word, count) and kn-pairs.tsv (previous word's line, next
word's line, count; lines numbered from 0), the two files SwipeEngine reads.
"""
import collections, os, sys

out, keep_words, keep_pairs = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
sources = [(s.rsplit('=', 1)[0], float(s.rsplit('=', 1)[1])) for s in sys.argv[4:]]
os.makedirs(out, exist_ok=True)
words, pairs = collections.Counter(), collections.Counter()
SCALE = 30_000_000  # the mix is scaled to about this many words, so counts stay whole numbers
for folder, share in sources:
    own = collections.Counter()
    with open(os.path.join(folder, 'words.tsv'), encoding='utf-8') as f:
        for line in f:
            w, c = line.rstrip('\n').split('\t')
            own[w] = int(c)
    factor = share * SCALE / sum(own.values())
    for w, c in own.items():
        words[w] += c * factor
    with open(os.path.join(folder, 'pairs.tsv'), encoding='utf-8') as f:
        for line in f:
            a, b, c = line.rstrip('\n').split('\t')
            pairs[(a, b)] += int(c) * factor

top = [(w, c) for w, c in words.most_common(keep_words) if round(c) >= 1]
index = {w: i for i, (w, _) in enumerate(top)}
with open(os.path.join(out, 'kn-words.tsv'), 'w', encoding='utf-8') as f:
    for w, c in top:
        f.write(f'{w}\t{round(c)}\n')
rows = []
for (a, b), c in pairs.most_common():
    if len(rows) >= keep_pairs or round(c) < 1:
        break
    if a in index and b in index:
        rows.append((index[a], index[b], round(c)))
with open(os.path.join(out, 'kn-pairs.tsv'), 'w') as f:
    for a, b, c in sorted(rows):
        f.write(f'{a}\t{b}\t{c}\n')
print(f'{out}: {len(top)} words, {len(rows)} pairs')

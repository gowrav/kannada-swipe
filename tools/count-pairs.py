#!/usr/bin/env python3
"""Counts which word follows which in a text file, for the words in kn-words.tsv.

Usage: tools/count-pairs.py <text file> <kn-words.tsv> <pairs output.tsv> <test sample output.tsv> [how many pairs]

Made for AI4Bharat's IndicCorp v2 (CC0), data/kn.txt. The last 4% of the file is
held back: pairs are not counted there, and a sample of its word pairs is written
as test data instead. Output lines are "previous word number, next word number,
count", numbering the lines of kn-words.tsv from 0.
"""
import collections, os, random, re, sys, unicodedata

source, words_file, out, sample_out = sys.argv[1:5]
keep = int(sys.argv[5]) if len(sys.argv) > 5 else 400000

index = {}
with open(words_file, encoding='utf-8') as f:
    for i, line in enumerate(f):
        index[line.split('\t')[0]] = i

strip = '"\'()[]{},;:-\u2018\u2019\u201c\u201d\u2013\u2014*'
ends = '.!?|\u0964'
held_from = os.path.getsize(source) * 0.96
pairs = collections.Counter()
held = []
read = 0
with open(source, 'rb') as f:
    for raw in f:
        read += len(raw)
        previous = None
        for token in raw.decode('utf-8', errors='ignore').split():
            stop = token[-1] in ends
            token = unicodedata.normalize('NFC', token.strip(strip + ends).replace('\u200c', '').replace('\u200d', ''))
            i = index.get(token)
            if i is not None and previous is not None:
                if read < held_from:
                    pairs[previous << 16 | i] += 1
                else:
                    held.append((previous, i))
            previous = None if stop else i

top = [(k, c) for k, c in pairs.most_common(keep) if c >= 3]
with open(out, 'w') as f:
    for k, c in sorted(top):
        f.write(f'{k >> 16}\t{k & 0xffff}\t{c}\n')
random.seed(2027)
names = list(index)
with open(sample_out, 'w', encoding='utf-8') as f:
    for a, b in random.sample(held, 4000):
        f.write(f'{names[a]}\t{names[b]}\n')
print(f'{sum(pairs.values())} pairs, {len(pairs)} different; kept {len(top)}, rarest kept appears {top[-1][1]} times; '
      f'kept pairs cover {sum(c for _, c in top) / sum(pairs.values()):.1%}; {len(held)} held back')

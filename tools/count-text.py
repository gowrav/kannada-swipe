#!/usr/bin/env python3
"""Counts Kannada words and word pairs in one text file, as one source for tools/mix-model.py.

Usage: tools/count-text.py <text file> <output folder> [share of lines to hold back, default 0.04]

Writes into the folder:
  words.tsv     word, count
  pairs.tsv     previous word, next word, count (pairs seen at least twice)
  heldout.tsv   previous word, next word: a sample of pairs from the held-back lines at the
                end of the file, which are not counted. Used to test models on text they
                have not seen.
"""
import collections, os, random, re, sys, unicodedata

source, folder = sys.argv[1], sys.argv[2]
held_share = float(sys.argv[3]) if len(sys.argv) > 3 else 0.04
os.makedirs(folder, exist_ok=True)

# A whole Kannada word: starts with a letter, has at least two letters.
whole = re.compile(r'^[\u0C85-\u0CB9\u0CDE\u0CE0\u0CE1][\u0C82-\u0CCD\u0CD5\u0CD6\u0CDE\u0CE0-\u0CE3]*$')
letter = re.compile(r'[\u0C85-\u0CB9\u0CDE\u0CE0\u0CE1]')
strip = '"\'()[]{}<>=,;:-\u2018\u2019\u201c\u201d\u2013\u2014*#|/\\'
ends = '.!?\u0964'
held_from = os.path.getsize(source) * (1 - held_share)
words, pairs, held = collections.Counter(), collections.Counter(), []
read = 0
with open(source, 'rb') as f:
    for raw in f:
        read += len(raw)
        previous = None
        for token in raw.decode('utf-8', errors='ignore').split():
            stop = token[-1] in ends
            token = unicodedata.normalize('NFC', token.strip(strip + ends).replace('\u200c', '').replace('\u200d', ''))
            ok = bool(whole.match(token)) and len(letter.findall(token)) >= 2 and not token.endswith('\u0CCD\u0CCD')
            if ok:
                if read < held_from:
                    words[token] += 1
                    if previous:
                        pairs[(previous, token)] += 1
                elif previous:
                    held.append((previous, token))
            previous = token if ok and not stop else None

with open(os.path.join(folder, 'words.tsv'), 'w', encoding='utf-8') as f:
    for w, c in words.most_common():
        f.write(f'{w}\t{c}\n')
kept = 0
with open(os.path.join(folder, 'pairs.tsv'), 'w', encoding='utf-8') as f:
    for (a, b), c in pairs.most_common():
        if c < 2:
            break
        kept += 1
        f.write(f'{a}\t{b}\t{c}\n')
random.seed(2027)
with open(os.path.join(folder, 'heldout.tsv'), 'w', encoding='utf-8') as f:
    for a, b in random.sample(held, min(3000, len(held))):
        f.write(f'{a}\t{b}\n')
print(f'{folder}: {sum(words.values())} words, {len(words)} different; {kept} pairs seen twice or more; {len(held)} pairs held back')

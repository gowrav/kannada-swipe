#!/usr/bin/env python3
"""Counts Kannada words in a text file and writes the most common ones.

Usage: tools/count-words.py <text file> <output.tsv> [how many words]

Made for AI4Bharat's IndicCorp v2 (CC0), data/kn.txt. Only the word and count
list is kept; the text itself is not stored in this repo.
"""
import collections, re, sys, unicodedata

source, out = sys.argv[1], sys.argv[2]
keep = int(sys.argv[3]) if len(sys.argv) > 3 else 50000

# A run of Kannada letters and signs, allowing the zero-width joiners used inside words.
word = re.compile(r'[\u0C82-\u0CCD\u0CD5\u0CD6\u0CDE\u0CE0-\u0CE3\u200C\u200D]+')
letter = re.compile(r'[\u0C85-\u0CB9\u0CDE\u0CE0\u0CE1]')
# A vowel sign, anusvara, visarga or virama cannot start a word.
bad_start = re.compile(r'^[\u0C82\u0C83\u0CBC-\u0CCD\u0CD5\u0CD6]')
counts = collections.Counter()
with open(source, encoding='utf-8', errors='ignore') as f:
    for line in f:
        for w in word.findall(line):
            w = unicodedata.normalize('NFC', w.replace('\u200C', '').replace('\u200D', ''))
            if len(letter.findall(w)) >= 2 and not bad_start.match(w) and not w.endswith('\u0CCD\u0CCD'):
                counts[w] += 1

total = sum(counts.values())
top = counts.most_common(keep)
covered = sum(c for _, c in top)
with open(out, 'w', encoding='utf-8') as f:
    for w, c in top:
        f.write(f'{w}\t{c}\n')
print(f'{total} words, {len(counts)} different; top {len(top)} cover {covered / total:.1%}; rarest kept appears {top[-1][1]} times')

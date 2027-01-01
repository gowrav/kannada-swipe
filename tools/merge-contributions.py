#!/usr/bin/env python3
"""Merges word-count files shared from the app into one source for tools/mix-model.py.

Usage: tools/merge-contributions.py <output folder> <shared .tsv file> ...

Each shared file has `word<TAB>count` lines, as the app's Share button writes them. Only whole
Kannada words of two or more letters are kept, with the same rules as tools/count-text.py, and
the counts from all files are added up. Writes into the folder:
  words.tsv   word, count, most common first
  pairs.tsv   empty: shared files hold no word pairs
Then mix it in like any other source, for example:
  tools/mix-model.py models/mix 100000 600000 counted/web=0.85 counted/chat=0.1 counted/shared=0.05
"""
import collections, os, re, sys, unicodedata

folder, files = sys.argv[1], sys.argv[2:]
whole = re.compile(r'^[\u0C85-\u0CB9\u0CDE\u0CE0\u0CE1][\u0C82-\u0CCD\u0CD5\u0CD6\u0CDE\u0CE0-\u0CE3]*$')
letter = re.compile(r'[\u0C85-\u0CB9\u0CDE\u0CE0\u0CE1]')
words = collections.Counter()
skipped = 0
for path in files:
    with open(path, encoding='utf-8') as f:
        for line in f:
            parts = line.rstrip('\n').split('\t')
            word = unicodedata.normalize('NFC', parts[0].replace('\u200c', '').replace('\u200d', ''))
            if len(parts) != 2 or not parts[1].isdigit() or not whole.match(word) or len(letter.findall(word)) < 2:
                skipped += 1
                continue
            words[word] += int(parts[1])
os.makedirs(folder, exist_ok=True)
with open(os.path.join(folder, 'words.tsv'), 'w', encoding='utf-8') as f:
    for w, c in words.most_common():
        f.write(f'{w}\t{c}\n')
open(os.path.join(folder, 'pairs.tsv'), 'w').close()
print(f'{folder}: {len(words)} words, {sum(words.values())} uses, from {len(files)} files; {skipped} lines skipped')

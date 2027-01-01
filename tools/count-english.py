#!/usr/bin/env python3
"""Makes the English word list the keyboard uses next to the Kannada one.

Usage: tools/count-english.py <output file> <how many words> <text file> ...

Counts plain English words (letters, with an optional apostrophe as in "don't") and writes
the most common ones as word, count lines, most common first. A word is written in lower
case unless it starts with a capital at least 95% of the time, like "India", or is "I'm".

The text is mostly news, where chat words such as "hello" and "bye" are rare, so the words in
CHAT are raised to at least the count of the 300th most common word.
"""
import collections, re, sys

out, keep, sources = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
CHAT = """hello hi hey bye ok okay thanks thank sorry please pls yes yeah yep no nope bro sis dude
lol haha good morning night evening congrats congratulations welcome sure cool nice great fine
done call meeting tomorrow today tonight later soon love miss happy birthday anniversary wish
wishes sweet dear friend friends send sent reached coming going wait free busy ready""".split()
token = re.compile(r"[A-Za-z]+(?:'[A-Za-z]+)?")
counts, capital = collections.Counter(), collections.Counter()
for source in sources:
    with open(source, encoding='utf-8', errors='ignore') as f:
        for line in f:
            for match in token.finditer(line.replace('\u2019', "'")):
                w = match.group()
                # Skip all-capital words longer than one letter (HTML, USA): mostly shouting or initials.
                if len(w) > 1 and w.isupper():
                    continue
                lower = w.lower()
                counts[lower] += 1
                if w[0].isupper():
                    capital[lower] += 1

total = sum(counts.values())
floor = sorted(counts.values(), reverse=True)[299]
for w in CHAT:
    counts[w] = max(counts[w], floor)
rows = []
for w, c in counts.most_common():
    letters = w.replace("'", '')
    # One-letter words cannot be swiped, and words seen fewer than 20 times are mostly typos.
    if len(letters) < 2 or c < 20:
        continue
    shown = w[0].upper() + w[1:] if capital[w] >= 0.95 * c or w.startswith("i'") else w
    rows.append((shown, c))
    if len(rows) >= keep:
        break
with open(out, 'w', encoding='utf-8') as f:
    for w, c in rows:
        f.write(f'{w}\t{c}\n')
print(f'{out}: {len(rows)} words, from {total} counted')

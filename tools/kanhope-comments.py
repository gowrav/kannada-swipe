#!/usr/bin/env python3
"""Writes the YouTube comments of KanHope as plain text, one comment per line.

Usage: tools/kanhope-comments.py <dataset folder of https://github.com/adeepH/kan_hope> > comments.txt

The repo's CSV files overlap: the same comment is in several of them. Each comment is kept
once, and the order is shuffled (always the same way), so that when tools/count-text.py
holds back the second half for testing, no test comment was also counted.
"""
import csv, glob, random, sys

seen, comments = set(), []
for path in sorted(glob.glob(sys.argv[1] + '/*.csv')):
    with open(path, encoding='utf-8') as f:
        tab = '\t' in f.readline()
        f.seek(0)
        rows = csv.reader(f, delimiter='\t' if tab else ',')
        next(rows, None)
        for row in rows:
            for cell in row:
                for text in cell.split('\n'):
                    text = text.strip()
                    if text and text not in ('Hope', 'Not-Hope') and not text.isdigit() and text not in seen:
                        seen.add(text)
                        comments.append(text)
random.seed(2027)
random.shuffle(comments)
print('\n'.join(comments))

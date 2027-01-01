#!/usr/bin/env python3
"""Writes the text of one Sangraha parquet file as plain text, one file per kind of source.

Usage: tools/sangraha-text.py <data-N.parquet> <output folder>

Needs pyarrow (pip install pyarrow). Writes web.txt, pdf.txt and speech.txt, one document
per line, ready for tools/count-text.py or tools/count-english.py. The files come from
https://huggingface.co/datasets/ai4bharat/sangraha, for example verified/kan/data-0.parquet.
"""
import os, sys
import pyarrow.parquet as pq

source, folder = sys.argv[1], sys.argv[2]
os.makedirs(folder, exist_ok=True)
table = pq.ParquetFile(source)
outs = {}
for group in range(table.num_row_groups):
    rows = table.read_row_group(group, columns=['text', 'type'])
    for text, kind in zip(rows.column('text').to_pylist(), rows.column('type').to_pylist()):
        if kind not in outs:
            outs[kind] = open(os.path.join(folder, kind + '.txt'), 'w', encoding='utf-8')
        outs[kind].write(text.rstrip('\n') + '\n')
for kind, f in outs.items():
    f.close()
    print(f'{folder}/{kind}.txt')

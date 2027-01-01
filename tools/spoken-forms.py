#!/usr/bin/env python3
"""Makes a source of spoken (colloquial) Kannada forms out of a counted source of written text.

Usage: tools/spoken-forms.py <counted source folder> <output folder>

Written Kannada says ಮಾಡುತ್ತೇನೆ where people say and chat ಮಾಡ್ತೀನಿ. Chat text is scarce, so
this rewrites the written forms found in a counted source (from tools/count-text.py) into
their usual spoken forms and keeps the counts, so a spoken form is as common as the written
form it came from. Word pairs are rewritten the same way. Mix the result in with
tools/mix-model.py and check the effect with tools/compare-models.sh.

The rules and the word table were drafted by an AI and have not been checked by a Kannada
reader. They follow the Bengaluru and Mysuru style of speech.
"""
import collections, os, re, sys

source, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)

V = '\u0CCD'  # virama
CONS = '[\u0C95-\u0CB9]'

# Whole words whose spoken form does not follow from a rule.
TABLE = {
    'ನನಗೆ': 'ನಂಗೆ', 'ನಿನಗೆ': 'ನಿಂಗೆ', 'ನಮಗೆ': 'ನಮ್ಗೆ', 'ನಿಮಗೆ': 'ನಿಮ್ಗೆ',
    'ಅವನಿಗೆ': 'ಅವ್ನಿಗೆ', 'ಅವಳಿಗೆ': 'ಅವ್ಳಿಗೆ', 'ಅವರಿಗೆ': 'ಅವ್ರಿಗೆ', 'ಇವರಿಗೆ': 'ಇವ್ರಿಗೆ',
    'ಅವನು': 'ಅವ್ನು', 'ಅವಳು': 'ಅವ್ಳು', 'ಅವರು': 'ಅವ್ರು', 'ಇವನು': 'ಇವ್ನು', 'ಇವಳು': 'ಇವ್ಳು', 'ಇವರು': 'ಇವ್ರು',
    'ಅವನ': 'ಅವ್ನ', 'ಅವಳ': 'ಅವ್ಳ', 'ಅವರ': 'ಅವ್ರ', 'ಯಾರಿಗೆ': 'ಯಾರ್ಗೆ',
    'ಎಂದು': 'ಅಂತ', 'ಎಂದರೆ': 'ಅಂದ್ರೆ', 'ಎಂದರು': 'ಅಂದ್ರು', 'ಎಂದ': 'ಅಂದ', 'ಎಂದೆ': 'ಅಂದೆ',
    'ಎನ್ನುತ್ತಾರೆ': 'ಅಂತಾರೆ', 'ಎನ್ನುತ್ತಾನೆ': 'ಅಂತಾನೆ', 'ಎನ್ನುತ್ತಾಳೆ': 'ಅಂತಾಳೆ', 'ಎನ್ನುತ್ತೇನೆ': 'ಅಂತೀನಿ',
    'ಎನ್ನುತ್ತೀಯ': 'ಅಂತೀಯ', 'ಎನ್ನುತ್ತಿದ್ದಾರೆ': 'ಅಂತಿದ್ದಾರೆ', 'ಎಂದುಕೊಂಡೆ': 'ಅಂದ್ಕೊಂಡೆ', 'ಎಂದುಕೊಂಡು': 'ಅಂದ್ಕೊಂಡು',
    'ಏನು': 'ಏನ್', 'ಹೇಗೆ': 'ಹೆಂಗೆ', 'ಹಾಗೆ': 'ಹಂಗೆ', 'ಹೀಗೆ': 'ಹಿಂಗೆ', 'ಹಾಗಾದರೆ': 'ಹಂಗಾದ್ರೆ',
    'ಹಾಗೇ': 'ಹಂಗೇ', 'ಹೀಗೇ': 'ಹಿಂಗೇ', 'ಹಾಗಿದ್ದರೆ': 'ಹಂಗಿದ್ರೆ', 'ಏಕೆ': 'ಯಾಕೆ', 'ಏಕೆಂದರೆ': 'ಯಾಕಂದ್ರೆ',
    'ಇಲ್ಲವೇ': 'ಇಲ್ವಾ', 'ಇಲ್ಲವಾ': 'ಇಲ್ವಾ', 'ಇಲ್ಲವೆ': 'ಇಲ್ವೆ', 'ಅಲ್ಲವೇ': 'ಅಲ್ವಾ', 'ಅಲ್ಲವಾ': 'ಅಲ್ವಾ', 'ಅಲ್ಲವೆ': 'ಅಲ್ವೆ',
    'ಹೌದೇ': 'ಹೌದಾ', 'ಇದೆಯೇ': 'ಇದ್ಯಾ', 'ಇದೆಯಾ': 'ಇದ್ಯಾ', 'ಇಲ್ಲದೆ': 'ಇಲ್ದೆ', 'ಇಲ್ಲದ': 'ಇಲ್ದ',
    'ಆಯಿತು': 'ಆಯ್ತು', 'ಹೋಯಿತು': 'ಹೋಯ್ತು', 'ಆಯಿತಾ': 'ಆಯ್ತಾ', 'ಆದರೆ': 'ಆದ್ರೆ', 'ಆದರೂ': 'ಆದ್ರೂ',
    'ಇದ್ದೇನೆ': 'ಇದೀನಿ', 'ಇದ್ದೇವೆ': 'ಇದೀವಿ', 'ಇದ್ದೀಯ': 'ಇದೀಯ', 'ಇದ್ದೀಯಾ': 'ಇದೀಯಾ', 'ಇದ್ದೀರಿ': 'ಇದೀರಿ', 'ಇದ್ದೀರಾ': 'ಇದೀರಾ',
    'ಇದ್ದಾನೆ': 'ಇದಾನೆ', 'ಇದ್ದಾಳೆ': 'ಇದಾಳೆ', 'ಇದ್ದಾರೆ': 'ಇದಾರೆ', 'ಇದ್ದರೆ': 'ಇದ್ರೆ', 'ಇದ್ದರು': 'ಇದ್ರು', 'ಇದ್ದರೂ': 'ಇದ್ರೂ',
    'ತೆಗೆದುಕೊಂಡು': 'ತಗೊಂಡು', 'ತೆಗೆದುಕೊ': 'ತಗೋ', 'ತೆಗೆದುಕೊಳ್ಳಿ': 'ತಗೊಳ್ಳಿ', 'ತೆಗೆದುಕೊಂಡೆ': 'ತಗೊಂಡೆ',
    'ತೆಗೆದುಕೊಂಡು ಬಾ': 'ತಗೊಂಡು ಬಾ', 'ಒಳ್ಳೆಯ': 'ಒಳ್ಳೆ', 'ಒಳ್ಳೆಯದು': 'ಒಳ್ಳೇದು', 'ಹೊರಗೆ': 'ಹೊರಗೆ',
    'ಎಷ್ಟು': 'ಎಷ್ಟು', 'ಮತ್ತೆ': 'ಮತ್ತೆ', 'ಒಂದು': 'ಒಂದ್', 'ಎರಡು': 'ಎರಡ್', 'ಯಾರು': 'ಯಾರ್', 'ಯಾವುದು': 'ಯಾವ್ದು',
    'ಯಾವುದೂ': 'ಯಾವ್ದೂ', 'ಯಾವುದೇ': 'ಯಾವ್ದೇ', 'ಇರಲಿ': 'ಇರ್ಲಿ', 'ಬರಲಿ': 'ಬರ್ಲಿ', 'ಆಗಲಿ': 'ಆಗ್ಲಿ', 'ಮಾಡಲಿ': 'ಮಾಡ್ಲಿ',
    'ಹೋಗಲಿ': 'ಹೋಗ್ಲಿ', 'ಗೊತ್ತಿಲ್ಲ': 'ಗೊತ್ತಿಲ್ಲ', 'ಬೇಕಾದರೆ': 'ಬೇಕಾದ್ರೆ', 'ಬೇಕೆಂದರೆ': 'ಬೇಕಂದ್ರೆ', 'ಸ್ವಲ್ಪ': 'ಸ್ವಲ್ಪ',
    'ನೋಡಿದರೆ': 'ನೋಡಿದ್ರೆ', 'ಅದಕ್ಕೆ': 'ಅದ್ಕೆ', 'ಇದಕ್ಕೆ': 'ಇದ್ಕೆ', 'ಯಾವುದಕ್ಕೆ': 'ಯಾವ್ದಕ್ಕೆ', 'ಅದನ್ನು': 'ಅದನ್ನ', 'ಇದನ್ನು': 'ಇದನ್ನ',
    'ಅದರಲ್ಲಿ': 'ಅದ್ರಲ್ಲಿ', 'ಇದರಲ್ಲಿ': 'ಇದ್ರಲ್ಲಿ', 'ಅದರಿಂದ': 'ಅದ್ರಿಂದ', 'ಇದರಿಂದ': 'ಇದ್ರಿಂದ', 'ಅದರ': 'ಅದ್ರ', 'ಇದರ': 'ಇದ್ರ',
    'ಮನೆಯಲ್ಲಿ': 'ಮನೇಲಿ', 'ಮನೆಗೆ': 'ಮನೆಗೆ', 'ಊರಿನಲ್ಲಿ': 'ಊರಲ್ಲಿ', 'ಕೆಲಸದಲ್ಲಿ': 'ಕೆಲಸದಲ್ಲಿ',
    'ಬರುವುದಿಲ್ಲ': 'ಬರಲ್ಲ', 'ಆಗುವುದಿಲ್ಲ': 'ಆಗಲ್ಲ', 'ಇರುವುದಿಲ್ಲ': 'ಇರಲ್ಲ', 'ಗೊತ್ತಾಗುವುದಿಲ್ಲ': 'ಗೊತ್ತಾಗಲ್ಲ',
}

def after_plain_consonant(word, at):
    """True if the letter before position `at` is a single consonant, not part of a cluster."""
    return at >= 1 and re.match(CONS, word[at - 1]) and (at < 2 or word[at - 2] != V) and word[at - 1] != 'ಯ'

# (ending in written form, ending in spoken form). The ending must follow a single consonant.
ENDINGS = [
    ('ುತ್ತಿದ್ದೇನೆ', V + 'ತಿದ್ದೀನಿ'), ('ುತ್ತಿದ್ದೇವೆ', V + 'ತಿದ್ದೀವಿ'), ('ುತ್ತಿದ್ದೀಯ', V + 'ತಿದ್ದೀಯ'),
    ('ುತ್ತಿದ್ದೀಯಾ', V + 'ತಿದ್ದೀಯಾ'), ('ುತ್ತಿದ್ದೀರಿ', V + 'ತಿದ್ದೀರಿ'), ('ುತ್ತಿದ್ದೀರಾ', V + 'ತಿದ್ದೀರಾ'),
    ('ುತ್ತಿದ್ದಾನೆ', V + 'ತಿದ್ದಾನೆ'), ('ುತ್ತಿದ್ದಾಳೆ', V + 'ತಿದ್ದಾಳೆ'), ('ುತ್ತಿದ್ದಾರೆ', V + 'ತಿದ್ದಾರೆ'),
    ('ುತ್ತಿದೆ', V + 'ತಿದೆ'), ('ುತ್ತಿವೆ', V + 'ತಿವೆ'), ('ುತ್ತಿದ್ದೆ', V + 'ತಿದ್ದೆ'), ('ುತ್ತಿದ್ದರು', V + 'ತಿದ್ರು'),
    ('ುತ್ತಿದ್ದ', V + 'ತಿದ್ದ'), ('ುತ್ತಿದ್ದಳು', V + 'ತಿದ್ಲು'), ('ುತ್ತಿದ್ದನು', V + 'ತಿದ್ದ'), ('ುತ್ತಿತ್ತು', V + 'ತಿತ್ತು'),
    ('ುತ್ತಿದ್ದೆವು', V + 'ತಿದ್ವಿ'), ('ುತ್ತಿರುವ', V + 'ತಿರೋ'), ('ುತ್ತಿದ್ದರೆ', V + 'ತಿದ್ರೆ'),
    ('ುತ್ತೇನೆ', V + 'ತೀನಿ'), ('ುತ್ತೇವೆ', V + 'ತೀವಿ'), ('ುತ್ತೀಯ', V + 'ತೀಯ'), ('ುತ್ತೀಯಾ', V + 'ತೀಯಾ'),
    ('ುತ್ತೀರಿ', V + 'ತೀರಿ'), ('ುತ್ತೀರಾ', V + 'ತೀರಾ'), ('ುತ್ತಾನೆ', V + 'ತಾನೆ'), ('ುತ್ತಾಳೆ', V + 'ತಾಳೆ'),
    ('ುತ್ತಾರೆ', V + 'ತಾರೆ'), ('ುತ್ತದೆ', 'ುತ್ತೆ'), ('ುತ್ತವೆ', V + 'ತವೆ'), ('ುತ್ತಾ', V + 'ತಾ'),
    ('ುವುದಿಲ್ಲ', 'ಲ್ಲ'), ('ುವುದು', 'ೋದು'), ('ುವುದನ್ನು', 'ೋದನ್ನ'), ('ುವುದಕ್ಕೆ', 'ೋಕೆ'), ('ುವುದರಿಂದ', 'ೋದ್ರಿಂದ'),
    ('ುವುದೇ', 'ೋದೇ'), ('ುವುದರಲ್ಲಿ', 'ೋದ್ರಲ್ಲಿ'), ('ುವುದಾದರೆ', 'ೋದಾದ್ರೆ'), ('ುವ', 'ೋ'),
    ('ಿಕೊಂಡು', V + 'ಕೊಂಡು'), ('ಿಕೊಂಡ', V + 'ಕೊಂಡ'), ('ಿಕೊಂಡೆ', V + 'ಕೊಂಡೆ'), ('ಿಕೊಳ್ಳಿ', V + 'ಕೊಳ್ಳಿ'),
    ('ಿಕೊ', V + 'ಕೋ'), ('ಿಕೊಂಡರು', V + 'ಕೊಂಡ್ರು'), ('ಿಕೊಂಡಿದ್ದಾರೆ', V + 'ಕೊಂಡಿದ್ದಾರೆ'), ('ಿಕೊಂಡಿದ್ದೇನೆ', V + 'ಕೊಂಡಿದ್ದೀನಿ'),
    ('ಿಕೊಳ್ಳುತ್ತೇನೆ', V + 'ಕೊಳ್ತೀನಿ'), ('ಿಕೊಳ್ಳಬೇಕು', V + 'ಕೋಬೇಕು'), ('ಿಕೊಂಡಿದೆ', V + 'ಕೊಂಡಿದೆ'),
    ('ಿದ್ದೇನೆ', 'ಿದ್ದೀನಿ'), ('ಿದ್ದೇವೆ', 'ಿದ್ದೀವಿ'), ('ಿದರೆ', 'ಿದ್ರೆ'), ('ಿದರು', 'ಿದ್ರು'), ('ಿದರೂ', 'ಿದ್ರೂ'),
    ('ಿದ್ದರೆ', 'ಿದ್ರೆ'), ('ಿದ್ದರು', 'ಿದ್ರು'), ('ಿದ್ದರೂ', 'ಿದ್ರೂ'), ('ಿದಳು', 'ಿದ್ಲು'),
]
ENDINGS.sort(key=lambda e: -len(e[0]))
LOOSE = [('ಂದರೆ', 'ಂದ್ರೆ'), ('ಂದರು', 'ಂದ್ರು'), ('ಂಡರೆ', 'ಂಡ್ರೆ'), ('ಂಡರು', 'ಂಡ್ರು'), ('ಟ್ಟರೆ', 'ಟ್ರೆ'), ('ಟ್ಟರು', 'ಟ್ರು')]

def spoken(word):
    if word in TABLE:
        return TABLE[word]
    for written, said in ENDINGS:
        at = len(word) - len(written)
        if at >= 1 and word.endswith(written) and after_plain_consonant(word, at):
            # ುವ alone is only safe on a verb-sized word.
            if written == 'ುವ' and at < 2:
                continue
            return word[:at] + said
    for written, said in LOOSE:
        if word.endswith(written) and len(word) > len(written):
            return word[:-len(written)] + said
    # Object ending: ಪುಸ್ತಕವನ್ನು is said ಪುಸ್ತಕವನ್ನ.
    if re.search('[ವಯದರಳನ]ನ್ನು$', word) and len(word) >= 6:
        return word[:-1]
    return None

words, made = collections.Counter(), {}
with open(os.path.join(source, 'words.tsv'), encoding='utf-8') as f:
    for line in f:
        w, c = line.rstrip('\n').split('\t')
        s = spoken(w)
        if s and s != w and int(c) >= 3:
            made[w] = s
            words[s] += int(c)
# Written text is nearly all "he, she, they", so "I" and "you" forms of even the commonest
# verbs are missing. For every verb stem used often enough, add each everyday spoken form at
# a small share of the stem's use, unless the text already gave it more.
PARADIGM = [V + t for t in ('ತೀನಿ', 'ತೀಯ', 'ತೀಯಾ', 'ತೀವಿ', 'ತೀರಿ', 'ತೀರಾ', 'ತಾನೆ', 'ತಾಳೆ', 'ತಾರೆ', 'ತಾರಾ',
                            'ತಿದ್ದೀನಿ', 'ತಿದ್ದೀಯ', 'ತಿದ್ದೀಯಾ', 'ತಿದ್ದೀವಿ', 'ತಿದ್ದೀರಾ', 'ತಿದ್ದಾರೆ', 'ತಿದೆ', 'ತಿಲ್ಲ')]
PARADIGM += ['ುತ್ತೆ', 'ಲ್ಲ', 'ೋದು', 'ೋಕೆ', 'ೋಣ', 'ಬೇಡ', 'ಬೇಕು', 'ಬೇಕಾ']
stems = collections.Counter()
with open(os.path.join(source, 'words.tsv'), encoding='utf-8') as f:
    for line in f:
        w, c = line.rstrip('\n').split('\t')
        at = w.find('ುತ್ತ')
        if at >= 1 and after_plain_consonant(w, at) and any(w[at:] == e[0] for e in ENDINGS):
            stems[w[:at]] += int(c)
added = 0
for stem, total in stems.items():
    if total < 300:
        continue
    for tail in PARADIGM:
        form = stem + tail
        if words[form] < total * 0.02:
            added += words[form] == 0
            words[form] = round(total * 0.02)
print(f'{sum(1 for t in stems.values() if t >= 300)} common verb stems, {added} forms added from their paradigms')

pairs = collections.Counter()
with open(os.path.join(source, 'pairs.tsv'), encoding='utf-8') as f:
    for line in f:
        a, b, c = line.rstrip('\n').split('\t')
        if a in made or b in made:
            pairs[(made.get(a, a), made.get(b, b))] += int(c)
with open(os.path.join(out, 'words.tsv'), 'w', encoding='utf-8') as f:
    for w, c in words.most_common():
        f.write(f'{w}\t{c}\n')
with open(os.path.join(out, 'pairs.tsv'), 'w', encoding='utf-8') as f:
    for (a, b), c in pairs.most_common():
        f.write(f'{a}\t{b}\t{c}\n')
print(f'{out}: {len(words)} spoken forms from {len(made)} written ones, {sum(words.values())} uses, {len(pairs)} pairs')
for w, c in words.most_common(40):
    print(' ', w, c, end=';')
print()

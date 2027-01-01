# Handover: Kannada swipe typing

Written 1 January 2027. Owner's GitHub account: `gowrav`.

## Goal

Swipe across an English (QWERTY) keyboard and get Kannada words, inside any app such as WhatsApp. The owner uses an iPhone and has a Mac.

## Where things stand

- A web prototype works: `web/index.html`, one self-contained file.
- Android already has this feature in Indic Keyboard (details below). Do not build an Android version.
- Nothing has been pushed, forked, or proposed to any project.
- No iPhone code exists yet.
- The repos `gowrav/kannada-swipe` and `gowrav/dictionaries` did not exist when this was written. The owner was asked to create the first and fork the second.

The owner has not yet chosen which task comes first, or tested Indic Keyboard.

## Task A: iPhone keyboard

Repo: `gowrav/kannada-swipe` (public, so GitHub's standard macOS runners are free). The owner chose the Mozilla Public License 2.0 on 1 January 2027, so commercial use is allowed and changes to these files must be shared.

Build an app plus a custom keyboard extension, in Swift:

1. Port the matcher, spelling rules and word list from `web/index.html` into a Swift package with no UI, with unit tests.
2. Keyboard extension: QWERTY layout, swipe trail, suggestion strip, space, delete, return, punctuation, and the next-keyboard (globe) key.
3. Keep the prototype's behaviour: best guess goes in at once; tapping a suggestion replaces it; delete right after a swipe removes the whole word; tapped letters become Kannada when space is pressed, and that word can be swiped afterwards.
4. Leave "Full Access" off (`RequestsOpenAccess` = false). No network use. Everything stays on the device.
5. Keep memory low: keyboard extensions have a tight limit. Measure on a real phone before enlarging the word list.
6. GitHub Actions: build and test on a macOS runner without signing.

Installing: open in Xcode on the owner's Mac, choose their Personal Team, connect the iPhone, Run. Free signing lasts 7 days per install. TestFlight and the App Store need the paid Apple Developer Program (US$99 a year).

Ask the owner for their macOS, Xcode and iOS versions before choosing a minimum iOS version. They were asked and have not answered.

Done when: the owner can swipe ಶುಭಾಶಯಗಳು into WhatsApp on their own iPhone.

## Task B: spoken Kannada words for Indic Keyboard

Repo: fork of https://github.com/jishnu7/dictionaries (reviewed at `b38b7aa`, GPLv2).

Its Kannada list comes from Wikipedia, so spoken forms are missing. Of the prototype's 389 listed words, these 21 are in neither `languages/kn/wordfreq.txt` nor `languages/kn/lexicon.txt`:

ಬಾ, ಇದ್ದೀನಿ, ಹೇಗಿದ್ದೀರಾ, ಹೇಗಿದ್ದೀಯಾ, ಚೆನ್ನಾಗಿದ್ದೀನಿ, ಚೆನ್ನಾಗಿದ್ದೇನೆ, ಮಾಡ್ತಿದ್ದೀರಾ, ಮಾಡ್ತಿದ್ದೀನಿ, ಹೋಗ್ತೀನಿ, ಮಾಡ್ತೀನಿ, ನೋಡ್ತೀನಿ, ಕೊಡ್ತೀನಿ, ಬರ್ತಾರೆ, ಹೋಗ್ತಾರೆ, ಶುಭರಾತ್ರಿ, ಹೋಗುತ್ತೆ, ಇದೀಯಾ, ಇದ್ದೀರಾ, ತಗೊಳ್ಳಿ, ಕೈ, ಸಿಗೋಣ

ಬಾ and ಕೈ are probably missing on purpose: the README says single-grapheme words are dropped. Leave them out.

Steps:

1. Draft a few hundred common spoken forms (-ತೀನಿ, -ತಾರೆ, -ತ್ತೆ, -ಇದ್ದೀರಾ and similar). Skip any already in the list.
2. The owner checks every word. They are the Kannada reader; the draft is not trustworthy without that.
3. Work out where the words belong. `wordfreq.txt` holds `word count` lines and is the main list. `lexicon.txt` is added at a floor frequency and is described as derived from the Alar dictionary (ODbL), so mixing ours into it may confuse attribution. Ask the maintainer first.
4. Build with `make lang LANG=kn` and check that the words reach `xlit_kn.dict`, the swipe dictionary.
5. Show the owner the pull request text and get their yes before opening it.

## What we learned about other keyboards

**Indic Keyboard** (Android, Apache 2.0, https://github.com/smc/Indic-Keyboard, reviewed at `65b513a`)
- `GESTURETYPING.md` describes swipe typing on transliteration layouts. The Play Store description advertises it.
- The Kannada pack (release v11) contains `xlit_kn.dict`.
- The F-Droid page showed 4.0.1 and did not mention swipe. We did not run the app on any source.
- The main repo is on GitLab: `indicproject/indic-keyboard`.

**HeliBoard** (Android, GPL-3.0): do not submit anything. `CONTRIBUTING.md` says pull requests are closed for now, and `AI_USAGE.md` prohibits AI-generated pull requests and issues. A personal fork is allowed by the licence but is not needed.

**iPhone:** Apple's feature list does not include Kannada under QuickPath (its swipe typing). No open-source iPhone keyboard that fits was found in a quick search.

## How the prototype works

All in the last `<script>` of `web/index.html`:

| Part | What it does |
|---|---|
| `TIERS` | Kannada words in three frequency groups |
| `PHRASES` | Short phrases that supply next-word suggestions |
| `code`, `OPT`, `spell` | Kannada to English letters, with variants (sh/s, th/t, aa/a, ee/i, oo/u, v/w, bh/b, dh/d) |
| `sample`, `route`, `match` | Resamples the swipe to 40 points, compares it with each spelling's path, then adds start/end distance, length, word frequency and previous word. Returns up to 4 words |
| `toKn`, `typed` | Rule-based conversion for tapped letters |
| `window.swipeTest` | Exposes the functions for tests |

Distances are in key widths, with row height set to 1.3.

Results on synthetic swipes, 859 spellings across 391 words. These are not real finger swipes, so treat them as an upper bound:

| Key offset noise (key widths) | First guess right | In the top 4 |
|---|---|---|
| 0.15 | 91% | 100% |
| 0.25 | 90% | 99.4% |
| 0.35 | 86% | 98.6% |

Known limits:
- 391 words, written by an AI and not yet checked by the owner.
- Tapped names lose long vowels: "girish" gives ಗಿರಿಶ್, "gireesh" gives ಗಿರೀಶ್.
- Accuracy will drop as the word list grows. Comparing against every spelling will also get slower; filter by first and last key, or walk a trie.

## Licences to settle before growing the word list

- The `jishnu7/dictionaries` repo is GPLv2, and its Kannada `lexicon.txt` derives from Alar (ODbL v1.0).
- Do not copy its data into this MPL 2.0 repo. GPL code and data in App Store apps is also a known point of conflict. Ask the maintainer, or find a word list with permissive terms.
- FUTO Swipe (https://swipe.futo.tech/) offers swipe models under its own licence, which requires a visible credit. Read it before use.

## Ask the owner before

- Opening any pull request, issue or comment on someone else's project.
- Choosing a licence, or publishing to TestFlight or the App Store.
- Paying for anything.

Apple ID sign-in and signing are done by the owner in Xcode. Never ask for their password.

## Start here

1. Ask which task comes first, A or B, and check that the repo it needs exists.
2. For A: commit `web/index.html` and this file, then port the matcher to Swift with tests that reproduce the table above.
3. For B: read the dictionaries README, then draft the word list for the owner to check.

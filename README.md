# Kannada Swipe

Swipe across an English (QWERTY) keyboard and get Kannada words. Slide through
`s-h-u-b-h-a-s-h-a-y-a-g-a-l-u` and the keyboard writes ಶುಭಾಶಯಗಳು.

Apple's own swipe typing does not cover Kannada, so this is an iPhone keyboard that does.
On Android, [Indic Keyboard](https://github.com/smc/Indic-Keyboard) already offers this.

<img src="docs/keyboard.png" width="300" alt="The keyboard in the iPhone simulator after swiping a word">

**Status:** early. The iPhone keyboard works in the simulator and swipes on an iPhone 15
running iOS 18. It has had very little real-world use so far.
It knows about 100,000 words: 391 hand-picked everyday words and phrases (drafted by an AI, not yet
checked by a Kannada reader) plus the most common words counted from a large text collection.
It also knows the 20,000 most common English words, so mixed Kannada and English chat works
without switching keyboards.

## What is here

| Folder | What it is |
|---|---|
| `web/` | The prototype: one HTML file. Open it in a phone browser to try swiping. |
| `Sources/KannadaSwipeCore/` | Swift package with the word list, spelling rules, swipe matcher and typing logic. No UI. |
| `Tests/` | Tests for the package, including a check that it gives the same answers as the prototype. |
| `ios/` | The iPhone app and its keyboard extension. |
| `tools/` | Scripts that build the word lists, compare them, and merge shared word counts. |

## How it works

- Each Kannada word is turned into the English spellings people use for it. Common variants
  are accepted: sh/s, th/t, aa/a, ee/i, oo/u, v/w, bh/b, dh/d.
- A swipe is compared with the ideal path through the letters of every spelling. The score
  also uses where the swipe starts and ends, its length, how common the word is, and the word
  before it.
- English words compete with the Kannada ones, but lose a little score, so an English word
  only goes in when the swipe fits it clearly better, or when the word before it is English.
  Otherwise the best English word, if it is close, takes the last place in the suggestions.
- The best guess goes in at once. Tap another suggestion to swap it. Delete right after a
  swipe removes the whole word. Holding delete repeats, faster and faster, and after about a
  second removes whole words.
- For a word it does not know, tap the letters and press space. The word is remembered on
  the phone and can be swiped from then on.
- One keyboard for both languages. The `En` key beside `123` switches to English: tapped
  letters then stay as they are, swipes favour English words, and shift comes on by itself at
  the start of a sentence. Without switching, a word started with shift stays English, and so
  do tapped letters that spell an English word and no Kannada word the keyboard knows.
- Select a word in the text and the suggestions show replacements: what its swipe offered, or
  else the words a swipe along the same letters could also have meant.
- The prepared word list is saved on the phone at the first start after each install, so later
  starts read it back in a few hundredths of a second instead of building it for a second or two.
  While a swipe is matched, spellings that cannot reach the best four are dropped early.

## Privacy

The keyboard works fully on the device and makes no network requests. Learned words are kept
in the keyboard's own storage on the phone. It works fully with "Allow Full Access" off, and
that is how it should be left unless you use the word count below.

### Optional: share which Kannada words you use

To help improve the word list, the keyboard can count the Kannada words you use, so that you
can share the counts. It is off unless you turn it on in the Kannada Swipe app, under "Help
improve the word list". What it does and does not do:

- It keeps one number per Kannada word you swipe or type and keep: how many times you used
  it. A swiped word that delete or another suggestion takes back at once is not counted.
- It keeps no sentences, no word order or word pairs, no times, and nothing that identifies
  you or the phone.
- It skips any word with digits or English letters, and fields for email, web addresses,
  numbers, phone numbers, one-time codes, user names, passwords and card details. (iOS already
  keeps other keyboards out of password fields.)
- Nothing is sent anywhere. The app shows the list, lets you delete words or clear them all,
  and has a Share button that makes a file of the words used at least 3 times, one
  `word<TAB>count` line each. You choose where it goes, through the usual share sheet.
- It needs "Allow Full Access", because iOS only lets a keyboard share a file with its own app
  (through an App Group) when that is on. iOS warns that a keyboard with Full Access could send
  what you type over the network; this one has no code that does. With Full Access off, the
  keyboard works as before and simply does not count.
- Turning counting off stops it. The list stays until you clear it.

The App Group is off in the project as shipped, because Xcode cannot register one from the
command line for a free Apple ID, and the build then fails to sign. Until it is on, the app
shows the word count as not available. To turn it on: open `ios/KannadaSwipe.xcodeproj` in
Xcode, and for both targets add the App Groups capability with `group.org.kannadaswipe.app`
under Signing & Capabilities, which should register the group for your team (this step has
not yet been tried with a free Apple ID). Then set
`WORD_COUNT_ENTITLEMENTS: WordCount.entitlements` in `ios/project.yml` and run
`cd ios && xcodegen`. If you use your own bundle identifiers, use your own group name too, in
`ios/WordCount.entitlements` and in `WordUsage.appGroup`.

To use shared files, add them up with `tools/merge-contributions.py`, which keeps only whole
Kannada words, and mix the result in like any other source:

```sh
tools/merge-contributions.py counted/shared kannada-word-counts*.tsv
tools/mix-model.py models/mix 100000 600000 counted/web=0.85 counted/chat=0.1 counted/shared=0.05
```

## Run the tests

```sh
swift test
```

On computer-generated sloppy swipes of the 391 hand-picked words, with all 100,000 Kannada
and 20,000 English words competing, the first guess is right about 88% of the time and the right
word is among the four suggestions about 98% of the time. Adding English changed neither the
first guess (87.8% with and without) nor the first guess on news (90.1%); the top four went from
98.3% to 97.9%, because an English word sometimes takes the last place.
On sloppy swipes of English words, drawn as often as they are used, the first guess is right
62% of the time and the word is among the four suggestions 98% of the time; after an English
word, 85% and 99%. With only the 391 words it was 94% and 99.9%. Real thumbs
will do worse.

The keyboard also knows which words tend to follow which (600,000 word pairs counted from the
same text). On pairs of words from news text the counts were not taken from, the first guess is
right 87% of the time without the previous word and 90% with it; for very sloppy swipes it is
64% and 73%. After a space, the suggestion bar offers likely next words.

Casual writing is much harder. On YouTube comments it has not seen, the keyboard knows 86% of
the words and the first guess is right about 71% of the time (82% and 67% before some comments
were mixed into the word counts). See "Comparing word-list models" below.

## Put it on your iPhone

You need a Mac with Xcode 16 or later, with the iOS platform installed, and iOS 16 or later
on the phone.

1. Open `ios/KannadaSwipe.xcodeproj` in Xcode.
2. Select the project, then for both targets (`KannadaSwipe` and `KannadaSwipeKeyboard`) open
   Signing & Capabilities, choose your team, and change the bundle identifier to something of
   your own, for example `com.yourname.kannadaswipe` and `com.yourname.kannadaswipe.keyboard`.
   The keyboard's identifier must start with the app's.
3. Connect the iPhone, choose it as the destination, and press Run.
4. On the phone: Settings, General, Keyboard, Keyboards, Add New Keyboard, Kannada Swipe.
   Leave Allow Full Access off unless you use the optional word count (see "Privacy").

With a free Apple ID the install lasts 7 days, then needs Run again.

The Xcode project is generated from `ios/project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen). After editing that file, run
`cd ios && xcodegen`.

## Test the keyboard in the simulator

A UI test switches to the real keyboard extension, taps and swipes on it, and checks the text.

```sh
xcrun simctl boot "iPhone 16"
tools/enable-sim-keyboard.sh booted
xcrun simctl shutdown booted && xcrun simctl boot "iPhone 16"
xcodebuild -project ios/KannadaSwipe.xcodeproj -scheme KannadaSwipe \
  -destination 'platform=iOS Simulator,name=iPhone 16' test
```

## Where the words come from

- `web/index.html` holds the 391 hand-picked words and the phrases used for next-word
  suggestions.
- `Sources/KannadaSwipeCore/Resources/kn-words.tsv` holds the 100,000 most common Kannada
  words with counts, and `kn-pairs.tsv` the 600,000 most common word pairs: previous word, next
  word (both as line numbers in `kn-words.tsv`, from 0) and count. They mix three sources:
  - 83%: the web pages in one file (`verified/kan/data-0.parquet`) of
    [Sangraha](https://huggingface.co/datasets/ai4bharat/sangraha) by AI4Bharat, licensed
    CC BY 4.0. That text is mostly news, so chatty spoken forms are thin.
  - 8%: spoken forms made from that same web text by `tools/spoken-forms.py`. It rewrites
    written forms into the way people say and chat them (ಮಾಡುತ್ತೇನೆ becomes ಮಾಡ್ತೀನಿ, ನನಗೆ becomes
    ನಂಗೆ, ಬಂದರೆ becomes ಬಂದ್ರೆ) and keeps their counts, and for 271 common verbs adds the "I" and
    "you" forms that news text never uses (ಬರ್ತೀಯಾ, ಹೋಗ್ತಿದ್ದೀನಿ). The rules were drafted by an AI
    and have not been checked by a Kannada reader.
  - 9%: half of the Kannada YouTube comments in [KanHope](https://github.com/adeepH/kan_hope)
    (Adeep Hande, Ruba Priyadharshini, Anbukkarasi Sampath, Kingston Pal Thamburaj, Prabakaran
    Chandran and Bharathi Raja Chakravarthi, "Hope Speech detection in under-resourced Kannada
    language", 2021; data on [Zenodo](https://zenodo.org/records/5006517), licensed CC BY 4.0).
    Only the word and pair counts are used, not the comments themselves. The other half of the
    comments is kept back for testing.
- `Sources/KannadaSwipeCore/Resources/en-words.tsv` holds the 20,000 most common English words
  with counts, made with `tools/count-english.py` from the English web pages in one file
  (`verified/eng/data-0.parquet`) of the same [Sangraha](https://huggingface.co/datasets/ai4bharat/sangraha)
  collection (CC BY 4.0). That text is mostly Indian news, so 61 chat words such as
  "hello", "bye" and "lol" (listed in the tool) are raised to the count of the 300th most
  common word.
- `Tests/KannadaSwipeCoreTests/Fixtures/running-text.tsv` is a sample of word pairs from
  [IndicCorp v2](https://huggingface.co/datasets/ai4bharat/IndicCorpV2) by AI4Bharat (CC0),
  used only for testing.

## Comparing word-list models

To try other text sources, count each one, mix them in chosen shares, and compare the
resulting models on text none of them has seen:

```sh
tools/count-text.py some-text.txt counted/some          # words, pairs and a held-back test sample
tools/mix-model.py models/mix 100000 600000 counted/web=0.8 counted/some=0.2
tools/compare-models.sh "mix=models/mix" "chat=counted/chat/heldout.tsv"
```

The comparison prints, for each model and test, the share of words the model knows at all,
how often the first guess is right, and how often the right word is among the four
suggestions, plus load time, memory and time per swipe.

To rebuild the shipped model from its sources:

```sh
tools/sangraha-text.py data-0.parquet text/kn                 # Sangraha verified/kan/data-0.parquet
tools/count-text.py text/kn/web.txt counted/web
tools/kanhope-comments.py kan_hope/dataset > comments.txt       # one copy of each comment, shuffled
tools/count-text.py comments.txt counted/chat 0.5              # count the first half, hold back the rest
tools/spoken-forms.py counted/web counted/spoken                 # spoken forms of the written words
tools/mix-model.py models/shipped 100000 600000 counted/web=0.828 counted/chat=0.092 counted/spoken=0.08
cp models/shipped/*.tsv Sources/KannadaSwipeCore/Resources/
# English: Sangraha verified/eng/data-0.parquet
tools/sangraha-text.py eng-data-0.parquet text/en
tools/count-english.py Sources/KannadaSwipeCore/Resources/en-words.tsv 20000 text/en/web.txt text/en/speech.txt
```

Results, tested on the held-back half of the KanHope comments as a stand-in for chat, on news
pairs from IndicCorp v2, and on held-back Sangraha web text. Each cell is: the share of words
the model knows, then how often the first guess is right.

| Model | Words | Chat | News | Web |
|---|---|---|---|---|
| Web 80%, book PDFs 20% (Sangraha), shipped before | 100,000 | 82% / 67% | 100% / 90% | 90% / 79% |
| Web 90%, half of the comments 10%, shipped before | 100,000 | 86% / 71% | 100% / 90% | 90% / 79% |
| Web 83%, comments 9%, spoken forms 8%, **shipped** | 100,000 | 86% / 71% | 100% / 90% | 90% / 78% |
| Web 80%, book PDFs 10%, comments 10% | 100,000 | 86% / 70% | 100% / 90% | 90% / 79% |

The spoken forms barely move these numbers, because the comments used for testing are mostly
about films and people, not "I" and "you" talk. What they change is how high everyday chat
words rank in the list: ಹೆಂಗೆ went from place 43,159 to 178, ಮಾಡ್ತಿದ್ದೀನಿ from 88,248 to 9,628,
and ಬರ್ತೀಯಾ, which was missing, is now at 16,935.

Mixing in a few thousand words of real casual text helps chat a lot and costs nothing on news
or web text. With very sloppy swipes the first guess on chat went from 53% to 58% right. The
files are about the same size as before, so memory (about 27 MB) and speed (about 10 ms a swipe
on a Mac) are unchanged.

Earlier comparisons used a split of the comments that was not recorded, so they cannot be
compared with the table above: on the new split the old model scores 67% instead of 68%, and
the comments mix 71% instead of 74%. (The KanHope files repeat each other, so a split without
removing repeats puts the same comments on both sides and flatters the mix; that is why
`tools/kanhope-comments.py` removes them.) They still show which sources help:

| Model | Words | Knows | First guess right |
|---|---|---|---|
| News and web (IndicCorp v2) | 50,000 | 77% | 65% |
| Books (Kannada Wikisource) | 50,000 | 64% | 53% |
| Web (Sangraha) | 50,000 | 78% | 66% |
| Web (Sangraha) | 100,000 | 83% | 68% |
| Web 80%, book PDFs 20% (Sangraha) | 100,000 | 83% | 68% |
| Web (Sangraha) | 200,000 | 87% | 70% |
| Web 90%, half of the comments 10% | 100,000 | 88% | 74% |

Books do not help with casual writing and a longer list helps a little. OPUS OpenSubtitles
Kannada was also tried and is unusable: its text has lost most vowel signs and spaces.

## Changing the word list

For the hand-picked words, edit `TIERS` and `PHRASES` in `web/index.html`, then run:

```sh
node tools/make-wordlist.mjs
node tools/make-golden.mjs
swift test
```

## Licence

[Mozilla Public License 2.0](LICENSE). You may use this for free or for profit, including inside
closed-source and paid apps. If you change any of the files in this repo and distribute the
result, you must publish your changed versions of those files under the same licence.

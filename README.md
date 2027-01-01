# Kannada Swipe

Swipe across an English (QWERTY) keyboard and get Kannada words. Slide through
`s-h-u-b-h-a-s-h-a-y-a-g-a-l-u` and the keyboard writes ಶುಭಾಶಯಗಳು.

Apple's own swipe typing does not cover Kannada, so this is an iPhone keyboard that does.
On Android, [Indic Keyboard](https://github.com/smc/Indic-Keyboard) already offers this.

<img src="docs/keyboard.png" width="300" alt="The keyboard in the iPhone simulator after swiping a word">

**Status:** early. The iPhone keyboard works in the simulator and swipes on an iPhone 15
running iOS 18. It has had very little real-world use so far.
It knows about 50,000 words: 391 hand-picked everyday words and phrases (drafted by an AI, not yet
checked by a Kannada reader) plus the most common words counted from a large text collection.

## What is here

| Folder | What it is |
|---|---|
| `web/` | The prototype: one HTML file. Open it in a phone browser to try swiping. |
| `Sources/KannadaSwipeCore/` | Swift package with the word list, spelling rules, swipe matcher and typing logic. No UI. |
| `Tests/` | Tests for the package, including a check that it gives the same answers as the prototype. |
| `ios/` | The iPhone app and its keyboard extension. |
| `tools/` | Scripts that copy the word list and reference answers out of `web/index.html`. |

## How it works

- Each Kannada word is turned into the English spellings people use for it. Common variants
  are accepted: sh/s, th/t, aa/a, ee/i, oo/u, v/w, bh/b, dh/d.
- A swipe is compared with the ideal path through the letters of every spelling. The score
  also uses where the swipe starts and ends, its length, how common the word is, and the word
  before it.
- The best guess goes in at once. Tap another suggestion to swap it. Delete right after a
  swipe removes the whole word.
- For a word it does not know, tap the letters and press space. The word is remembered on
  the phone and can be swiped from then on.

## Privacy

The keyboard works fully on the device. It makes no network requests and does not ask for
"Allow Full Access". Learned words are kept in the keyboard's own storage on the phone.

## Run the tests

```sh
swift test
```

On computer-generated sloppy swipes of the 391 hand-picked words, with all 50,000 words
competing, the first guess is right about 89% of the time and the right word is among the four
suggestions about 99% of the time. With only the 391 words it was 94% and 99.9%. Real thumbs
will do worse.

The keyboard also knows which words tend to follow which (400,000 word pairs counted from the
same text). On pairs of words from text the counts were not taken from, the first guess is
right 87% of the time without the previous word and 90% with it; for very sloppy swipes it is
67% and 76%. After a space, the suggestion bar offers likely next words. The text is mostly
news and web pages, so chat-style Kannada is predicted less well.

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
   Leave Allow Full Access off.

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
- `Sources/KannadaSwipeCore/Resources/kn-words.tsv` holds the 50,000 most common Kannada words
  and how often each appeared, counted with `tools/count-words.py` from the first 500 MB of the
  Kannada text in [IndicCorp v2](https://huggingface.co/datasets/ai4bharat/IndicCorpV2) by
  AI4Bharat, which is released as CC0. That text is mostly news and web pages, so chatty spoken
  forms are thin.
- `Sources/KannadaSwipeCore/Resources/kn-pairs.tsv` holds the 400,000 most common word pairs
  from the same text, counted with `tools/count-pairs.py`. Each line is the previous word, the
  next word (both as line numbers in `kn-words.tsv`, from 0) and the count.

## Comparing word-list models

To try other text sources, count each one, mix them in chosen shares, and compare the
resulting models on text none of them has seen:

```sh
tools/count-text.py some-text.txt counted/some          # words, pairs and a held-back test sample
tools/mix-model.py models/mix 50000 400000 counted/news=0.5 counted/some=0.5
tools/compare-models.sh "mix=models/mix" "chat=counted/chat/heldout.tsv"
```

The comparison prints, for each model and test, the share of words the model knows at all,
how often the first guess is right, and how often the right word is among the four
suggestions. First results, 50,000 words each, tested on casual YouTube comments
([KanHope](https://github.com/adeepH/kan_hope), CC BY 4.0): the news and web model knows 77%
of the words and gets 65% right first time; a model from Kannada Wikisource books knows 64%
and gets 53%. So books do not help with casual writing, and the main weakness is words the
keyboard has never seen.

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

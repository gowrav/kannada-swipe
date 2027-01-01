# Kannada Swipe

Swipe across an English (QWERTY) keyboard and get Kannada words. Slide through
`s-h-u-b-h-a-s-h-a-y-a-g-a-l-u` and the keyboard writes ಶುಭಾಶಯಗಳು.

Apple's own swipe typing does not cover Kannada, so this is an iPhone keyboard that does.
On Android, [Indic Keyboard](https://github.com/smc/Indic-Keyboard) already offers this.

<img src="docs/keyboard.png" width="300" alt="The keyboard in the iPhone simulator after swiping a word">

**Status:** early. The iPhone keyboard works in the simulator and has been installed on an
iPhone 15 running iOS 18, where it still needs real-world testing.
The word list has 391 words, drafted by an AI and not yet checked by a Kannada reader.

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

On computer-generated sloppy swipes, the first guess is right about 94% of the time and the
right word is among the four suggestions about 99.9% of the time. Real thumbs will do worse,
and accuracy will drop as the word list grows.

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

## Changing the word list

Edit `TIERS` and `PHRASES` in `web/index.html`, then run:

```sh
node tools/make-wordlist.mjs
node tools/make-golden.mjs
swift test
```

## Licence

[Mozilla Public License 2.0](LICENSE). You may use this for free or for profit, including inside
closed-source and paid apps. If you change any of the files in this repo and distribute the
result, you must publish your changed versions of those files under the same licence.

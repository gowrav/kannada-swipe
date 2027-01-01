#!/bin/sh
# Turns the Kannada Swipe keyboard on in a booted simulator, so the UI tests can reach it.
# Usage: tools/enable-sim-keyboard.sh <simulator id or "booted">
set -e
DEVICE="${1:-booted}"
xcrun simctl spawn "$DEVICE" defaults write -g AppleKeyboards -array "en_US@sw=QWERTY;hw=Automatic" "org.kannadaswipe.app.keyboard"
xcrun simctl spawn "$DEVICE" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl spawn "$DEVICE" defaults write com.apple.keyboard.preferences DidShowMultilingualKeyboardIntroduction -bool true
echo "Restart the simulator for this to take effect."

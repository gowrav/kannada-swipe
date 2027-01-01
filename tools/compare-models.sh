#!/bin/sh
# Compares word-list models side by side on text they have not seen.
#
# Usage: tools/compare-models.sh "name=model folder,..." "name=test file,..." [pairs per test]
#
# Model folders come from tools/mix-model.py. Test files are the heldout.tsv files from
# tools/count-text.py, or Tests/KannadaSwipeCoreTests/Fixtures/running-text.tsv.
# Prints, for each model and test: the share of words the model knows, first guess right,
# right word in the four suggestions, and first guess right for very sloppy swipes.
cd "$(dirname "$0")/.." || exit 1
KN_MODELS="$1" KN_TESTS="$2" KN_PAIRS="${3:-1500}" \
  swift test -c release -Xswiftc -enable-testing --filter ModelComparisonTests 2>&1 | grep -E "COMPARE|error" | sed 's/^COMPARE //'

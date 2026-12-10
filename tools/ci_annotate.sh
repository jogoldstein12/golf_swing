#!/bin/bash
# Turns compiler/test failures in xcodebuild or `swift test` logs into GitHub
# annotations (so they show on the run summary and through the checks API).
# Usage: ci_annotate.sh <log>...
for log in "$@"; do
  [ -f "$log" ] || continue
  grep -E "(: error: |error: |XCTAssert|: error -|\] failed|Fatal error|\*\* .* FAILED \*\*)" "$log" \
    | sed -E 's#^/Users/runner/work/[^/]+/[^/]+/##' | awk '!seen[$0]++' | head -40 \
    | while IFS= read -r line; do
        if [[ "$line" =~ ^([^:]+\.swift):([0-9]+):([0-9]+:)?\ error:\ (.*)$ ]]; then
          echo "::error file=${BASH_REMATCH[1]},line=${BASH_REMATCH[2]}::${BASH_REMATCH[4]}"
        else
          echo "::error::${line}"
        fi
      done
done
exit 0

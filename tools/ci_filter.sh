#!/bin/bash
# Keeps xcodebuild's CI log readable: compiler diagnostics, test results, and the
# final verdict. The full log is tee'd to a file before this filter.
grep --line-buffered -E "(error|warning): |^(Test (Suite|Case)|Executed|\*\* )|Testing (started|failed)|^\s+(Executed|t =)|failed|BUILD|TEST" || true

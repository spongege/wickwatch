#!/bin/bash
set -euo pipefail
target=$1
output="$RUNNER_TEMP/wickwatch-$target.log"
if make "$target" 2>&1 | tee "$output"; then
    exit 0
fi
{
    echo "### make $target"
    echo '```text'
    tail -55 "$output"
    echo '```'
} >> "$GITHUB_STEP_SUMMARY"
while IFS= read -r line; do
    printf '::error title=make %s::%s\n' "$target" "${line//%/%25}"
done < <({ grep -Ei 'error:|expectation failed|recorded an issue|failed after|assertionerror|traceback|abort trap' "$output" | head -8 || true; tail -2 "$output"; })
exit 1

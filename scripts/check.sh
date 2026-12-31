#!/usr/bin/env bash
# Checks, tests and lints the code. The pre-push hook and GitHub both run this.
set -euo pipefail
cd "$(dirname "$0")/.."

blood pkg fetch
blood check
blood test
blood lint
native/exact_test.sh
native/using_test.sh
app/native/picker_test.sh
if ! git diff --quiet -- package.lock; then
    echo "package.lock changed. commit it." >&2
    exit 1
fi

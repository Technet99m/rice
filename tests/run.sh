#!/usr/bin/env bash
# Run the tests of all apps.
cd "$(dirname "$0")/.." || exit
failed=0
for test in tests/bootstrap.sh tests/links.sh mybar/tests/status.sh quick-launch/tests/run.sh; do
    echo "== $test"
    bash "$test" || failed=1
done
exit "$failed"

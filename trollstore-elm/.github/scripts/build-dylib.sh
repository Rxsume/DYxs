#!/usr/bin/env bash
set -euo pipefail

rm -rf packages
mkdir -p packages

make dylib FINALPACKAGE=1

test -f packages/ElmTroll.dylib
file packages/ElmTroll.dylib
ls -la packages/

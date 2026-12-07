#!/bin/zsh
# Tray model checks (no screen needed).
set -e
cd "$(dirname "$0")"
OUT="$(mktemp -d)/tossover-tests"
swiftc tests/main.swift tray.swift format.swift -o "$OUT"
"$OUT"

#!/bin/zsh
# Tray model checks (no screen needed).
set -e
cd "$(dirname "$0")"
OUT="$(mktemp -d)/tossover-tests"
swiftc tests/main.swift tray.swift format.swift source.swift connect.swift card.swift cleanup.swift pdfpage.swift -o "$OUT"
"$OUT"

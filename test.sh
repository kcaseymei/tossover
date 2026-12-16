#!/bin/zsh
# Tray model checks (no screen needed).
set -e
cd "$(dirname "$0")"
OUT="$(mktemp -d)/tossover-tests"
swiftc tests/main.swift tray.swift chatcopy.swift chatpaste.swift format.swift source.swift permissions.swift menus.swift connect.swift card.swift cleanup.swift pdfpage.swift hotkeys.swift -o "$OUT"
"$OUT"
# The shortcut-migration checks use their own defaults domain; leave nothing behind.
defaults delete tossover-tests-shortcuts >/dev/null 2>&1 || true
rm -f ~/Library/Preferences/tossover-tests-shortcuts.plist

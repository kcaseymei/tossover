#!/bin/zsh
# Mac pickup against the local relay. Start it first: cd relay && npx wrangler dev
set -e
cd "$(dirname "$0")/../.."
OUT="$(mktemp -d)/phone-e2e"
swiftc tests/phone/main.swift phone.swift tray.swift -o "$OUT"
TOSSOVER_RELAY="${RELAY:-http://127.0.0.1:8787}" "$OUT" "$PWD/relay"

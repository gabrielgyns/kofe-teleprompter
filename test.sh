#!/bin/bash
# Testa o acompanhamento da leitura (Matcher.swift).
set -e
cd "$(dirname "$0")"
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
swiftc Matcher.swift tests/main.swift -o "$OUT/tests"
"$OUT/tests"

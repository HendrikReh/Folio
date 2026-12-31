#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
host="$(dirname "$(xcrun --find swiftc)")/../lib/swift/host"
swift package dump-package | swift -I "$host" -L "$host" -lSwiftSyntax -lSwiftParser scripts/architecture.swift

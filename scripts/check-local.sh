#!/bin/bash
# Run from any directory. Stop on the first failed build or test.
set -euo pipefail
cd "$(dirname "$0")/.."

# Swift Testing needs full Xcode. Honor an explicit selection. When only the
# standalone tools are selected, also check the checkout's volume for Xcode.
if [[ -z "${DEVELOPER_DIR:-}" && "$(xcode-select -p)" == /Library/Developer/CommandLineTools ]]; then
    applications=(/Applications)
    if [[ "$PWD" == /Volumes/* ]]; then
        path_on_volume="${PWD#/Volumes/}"
        applications+=("/Volumes/${path_on_volume%%/*}/Applications")
    fi
    for directory in "${applications[@]}"; do
        if [[ -x "$directory/Xcode.app/Contents/Developer/usr/bin/xcodebuild" ]]; then
            export DEVELOPER_DIR="$directory/Xcode.app/Contents/Developer"
            break
        fi
    done
fi

set -x
./scripts/check-architecture.sh
./scripts/check-branding.sh
python3 Tests/branding-regression.py
python3 Tests/release-regression.py
python3 Tests/build-commit-regression.py
python3 -B scripts/test_macos_release.py
python3 -B scripts/test_release_report.py
python3 -B scripts/test_configure_macos.py
python3 -B scripts/test_interaction_report.py
python3 -B scripts/test_weekly_checks.py
swift build --disable-automatic-resolution
swift test --disable-automatic-resolution
python3 Tests/cli-regression.py .build/debug/folio-cli
python3 Tests/manual-examples.py .build/debug/folio-cli
swift test --disable-automatic-resolution -c release -Xswiftc -enable-testing

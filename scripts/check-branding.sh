#!/bin/bash
# Compare the current generator's output with the artwork committed in HEAD.
set -euo pipefail
cd "$(dirname "$0")/.."

scratch=$(mktemp -d "${TMPDIR:-/tmp}/folio-branding.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/committed" "$scratch/generated"
git archive HEAD:Branding | tar -xf - -C "$scratch/committed"

# The generator writes beside its own source. Start with no pre-existing assets
# so removing an output from the generator also fails the comparison.
cp Branding/make-branding.swift "$scratch/generated/"
(
    cd "$scratch/generated"
    swift make-branding.swift
)

if ! (cd "$scratch" && diff -qr -x make-branding.swift committed generated); then
    echo "Regenerated artwork differs from the files committed in Branding/." >&2
    exit 1
fi

# Also catch a local edit or deletion that regeneration would otherwise hide.
if ! git diff --exit-code --name-status HEAD -- Branding ':!Branding/make-branding.swift'; then
    echo "The artwork in the checkout differs from HEAD." >&2
    exit 1
fi
echo "Branding assets match the committed files byte for byte."

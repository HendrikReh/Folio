#!/bin/sh
# Write the commit a build is made from as Swift source.
# The BuildCommit plugin runs this before every build:
#   write-build-commit.sh <package folder> <output folder>
#
# Without Git, outside a checkout or inside somebody else's, the commit stays empty.
# Nothing is written into the checkout, not even Git's index.
set -eu
package=$1
output=$2

# A Git hook that starts a build would point these at its own repository.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX

commit=
modified=false
# The prefix is empty only at the top of a checkout. A source archive unpacked inside
# another repository must not take that one's commit.
if prefix=$(git -C "$package" rev-parse --show-prefix 2>/dev/null) && [ -z "$prefix" ]; then
    commit=$(git -C "$package" rev-parse --verify HEAD 2>/dev/null) || commit=
fi
if [ -n "$commit" ]; then
    # Only what goes into the app counts. An unknown state counts as modified.
    changes=$(git --no-optional-locks -C "$package" status --porcelain -- \
        Package.swift Package.resolved Plugins Sources 2>/dev/null) || changes=unknown
    [ -z "$changes" ] || modified=true
fi

source="// Written by scripts/write-build-commit.sh before every build.
enum BuildCommit {
    static let id = \"$commit\"
    static let isModified = $modified
}"
file=$output/BuildCommit.swift
mkdir -p "$output"
# An unchanged file keeps its date, so nothing is compiled again.
if [ "$(cat "$file" 2>/dev/null)" != "$source" ]; then
    printf '%s\n' "$source" > "$file.new"
    mv "$file.new" "$file"
fi

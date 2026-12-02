#!/bin/bash
# Checks that this computer builds with the key that the published apps
# carry. Every published app has the same hidden key (protocol/lib/token.dart)
# and talks only to apps with that key, so a download built with another
# one could not find the apps people already have.
#
# tool/release_key_mark.txt holds a mark of the right key: the first twelve
# letters of its SHA-256. The mark says nothing about the key itself.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
file="$root/protocol/lib/token.dart"
if [ ! -f "$file" ]; then
  echo "protocol/lib/token.dart is missing. A published app needs the key" >&2
  echo "of the earlier published apps: copy the file by hand from the" >&2
  echo "computer they were built on (docs/releasing.md)." >&2
  exit 1
fi
want="$(tr -d '[:space:]' < "$root/tool/release_key_mark.txt")"
have="$(sed -n "s/.*kToken = '\([0-9a-f]*\)'.*/\1/p" "$file" | tr -d '\n' | shasum -a 256 | cut -c1-12)"
if [ "$have" != "$want" ]; then
  echo "protocol/lib/token.dart on this computer is not the key of the" >&2
  echo "published apps. An app built here would not talk to them. Copy the" >&2
  echo "file by hand from the computer they were built on" >&2
  echo "(docs/releasing.md)." >&2
  exit 1
fi

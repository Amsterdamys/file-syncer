#!/bin/bash
# Checks that this computer builds with the key that the published apps
# carry. Every published app has the same hidden key (protocol/lib/token.dart)
# and talks only to apps with that key, so a download built with another
# one could not find the apps people already have.
#
# tool/release_key_mark.txt holds a mark of the right key: the first twelve
# letters of its SHA-256. The mark says nothing about the key itself.
#
# The key is read whatever lines the file is broken into: `dart format`
# puts the value on a line of its own. A file no key can be read from is
# refused, never taken for the right one.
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
key="$(tr -d '[:space:]' < "$file" | sed -n "s/.*kToken='\([0-9a-f]\{1,\}\)'.*/\1/p")"
if [ -z "$key" ]; then
  echo "No key can be read from protocol/lib/token.dart: it must hold" >&2
  echo "const String kToken = '<letters a-f and digits>';" >&2
  exit 1
fi
have="$(printf '%s' "$key" | shasum -a 256 | cut -c1-12)"
if [ "$have" != "$want" ]; then
  echo "protocol/lib/token.dart on this computer is not the key of the" >&2
  echo "published apps. An app built here would not talk to them. Copy the" >&2
  echo "file by hand from the computer they were built on" >&2
  echo "(docs/releasing.md)." >&2
  exit 1
fi

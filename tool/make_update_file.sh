#!/bin/bash
# Makes dist/update.json and dist/update.json.sig: the two small files that
# tell the installed apps of the new version. Run it when the three files
# of the release are in dist/ (docs/releasing.md). It signs with the key at
# ~/.config/file-syncer/update-signing.key and writes nothing unless the
# result is one the published apps will take.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root/app"
dart run tool/update_file.dart sign "$root/dist"

#!/bin/bash
# Makes app/assets/link/cipher.js: the cipher with which the page behind a
# shared link unlocks what it gets. A browser offers a page none of its own
# over plain HTTP, so the page brings one: XChaCha20-Poly1305 out of
# @noble/ciphers (MIT licence, audited), and nothing else of it.
#
# The result is in git, and the app never downloads anything. Run this only
# to take a newer version: change the three values below (npm shows the
# integrity with `npm view @noble/ciphers@<version> dist.integrity`), then
# run app/test/link_web_test.dart, protocol/test/seal_test.dart and
# tool/check_link_page.mjs.
#
# Needs node with npm, and the network.
set -euo pipefail
cd "$(dirname "$0")/.."

version=2.5.0
integrity=sha512-8GB6VZwFrAex77/Mu3UBHhoTKxod8lc0yXxoGyhhyp9uXDLBVE4LoIQCJyOcQInmU7s7GcT0jqa3Vm7aTu7Xww==
esbuild=0.28.2

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

(cd "$work" && npm pack --silent "@noble/ciphers@$version" >/dev/null)
file=$work/noble-ciphers-$version.tgz
got=sha512-$(openssl dgst -sha512 -binary "$file" | base64 | tr -d '\n')
if [ "$got" != "$integrity" ]; then
  echo "The package that came is not the one this script knows." >&2
  exit 1
fi
mkdir "$work/noble" "$work/tools"
tar -xzf "$file" -C "$work/noble"
npm install --silent --no-save --ignore-scripts --prefix "$work/tools" \
  "esbuild@$esbuild" >/dev/null

echo "export { xchacha20poly1305 } from './package/chacha.js';" \
  > "$work/noble/entry.js"
mkdir -p app/assets/link
out=app/assets/link/cipher.js
{
  echo "/* XChaCha20-Poly1305 of @noble/ciphers $version, made by"
  echo "   tool/make_link_cipher.sh. Do not edit. Its licence:"
  echo
  sed 's/^/   /; s/ *$//' "$work/noble/package/LICENSE"
  echo "*/"
  "$work/tools/node_modules/.bin/esbuild" "$work/noble/entry.js" \
    --bundle --minify --format=iife --global-name=cipher \
    --target=es2020 --legal-comments=none --charset=ascii --log-level=error
} > "$work/cipher.js"
# In a page it stands between <script> and </script>.
if grep -q '</script' "$work/cipher.js"; then
  echo "The bundle would end the page's script." >&2
  exit 1
fi
mv "$work/cipher.js" "$out"
echo "$out: $(wc -c < "$out" | tr -d ' ') bytes"

#!/bin/bash
# Makes app/assets/link/cipher.js: what the page behind a shared link
# unlocks with. A browser offers a page no cipher of its own over plain
# HTTP, so the page brings what it needs: XChaCha20-Poly1305 and HChaCha20
# out of @noble/ciphers, and X25519 out of @noble/curves (MIT licence,
# audited), and nothing else of them.
#
# The result is in git, and the app never downloads anything. Run this only
# to take newer versions: change the values below (npm shows the integrity
# with `npm view @noble/ciphers@<version> dist.integrity`), then run
# app/test/link_web_test.dart, the link, seal and x25519 tests of
# protocol/, and tool/check_link_page.mjs.
#
# Needs node with npm, and the network.
set -euo pipefail
cd "$(dirname "$0")/.."

ciphers=2.5.0
ciphers_integrity=sha512-8GB6VZwFrAex77/Mu3UBHhoTKxod8lc0yXxoGyhhyp9uXDLBVE4LoIQCJyOcQInmU7s7GcT0jqa3Vm7aTu7Xww==
curves=2.5.1
curves_integrity=sha512-1FShlPp+nntgIrpGmAShGLiF/hOJGFV7oP99Wckc1VQEXnt9NURZQqXwdAe9f/1lC3tbYs30ca3tiGI/Kg0wdQ==
# What the curves are written with.
hashes=2.5.1
hashes_integrity=sha512-mhnBGOEFngMqupzVZ3fN0kiDrb5SMM9mXnG3FE4FlUSR+wRlaUr1P5GGvTc7aaiZfW5ZtDwPMILuy7IyNpIE4g==
esbuild=0.28.2

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# fetch NAME VERSION INTEGRITY: the package, where the others find it.
fetch() {
  (cd "$work" && npm pack --silent "@noble/$1@$2" >/dev/null)
  local file=$work/noble-$1-$2.tgz
  local got
  got=sha512-$(openssl dgst -sha512 -binary "$file" | base64 | tr -d '\n')
  if [ "$got" != "$3" ]; then
    echo "@noble/$1 is not the one this script knows." >&2
    exit 1
  fi
  mkdir -p "$work/node_modules/@noble/$1"
  tar -xzf "$file" -C "$work/node_modules/@noble/$1" --strip-components 1
}
fetch ciphers "$ciphers" "$ciphers_integrity"
fetch curves "$curves" "$curves_integrity"
fetch hashes "$hashes" "$hashes_integrity"
mkdir "$work/tools"
npm install --silent --no-save --ignore-scripts --prefix "$work/tools" \
  "esbuild@$esbuild" >/dev/null

# X25519 as the library's own example for `montgomery` has it. Its ready
# `x25519` brings tables that are only worth their while for many keys, and
# a page makes one.
cat > "$work/entry.js" <<'JS'
export { hchacha, xchacha20poly1305 } from '@noble/ciphers/chacha.js';
import { montgomery } from '@noble/curves/abstract/montgomery.js';
import { pow } from '@noble/curves/abstract/modular.js';
const P = 2n ** 255n - 19n;
export const x25519 = montgomery({
  P,
  type: 'x25519',
  adjustScalarBytes: (bytes) => {
    bytes[0] &= 248;
    bytes[31] &= 127;
    bytes[31] |= 64;
    return bytes;
  },
  powPminus2: (x) => pow(x, P - 2n, P),
});
JS
mkdir -p app/assets/link
out=app/assets/link/cipher.js
{
  echo "/* Of @noble/ciphers $ciphers and @noble/curves $curves, made by"
  echo "   tool/make_link_cipher.sh. Do not edit. The licence of both:"
  echo
  sed 's/^/   /; s/ *$//' "$work/node_modules/@noble/ciphers/LICENSE"
  echo "*/"
  "$work/tools/node_modules/.bin/esbuild" "$work/entry.js" \
    --bundle --minify --format=iife --global-name=cipher \
    --target=es2020 --legal-comments=none --charset=ascii --log-level=error
} > "$work/cipher.js"
for one in curves hashes; do
  if ! diff -q <(grep -v '^Copyright' "$work/node_modules/@noble/ciphers/LICENSE") \
      <(grep -v '^Copyright' "$work/node_modules/@noble/$one/LICENSE") >/dev/null; then
    echo "@noble/$one has another licence: say so in the file." >&2
    exit 1
  fi
done
# In a page it stands between <script> and </script>.
if grep -q '</script' "$work/cipher.js"; then
  echo "The bundle would end the page's script." >&2
  exit 1
fi
mv "$work/cipher.js" "$out"
echo "$out: $(wc -c < "$out" | tr -d ' ') bytes"

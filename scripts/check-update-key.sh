#!/bin/bash
# The key that will sign this release's updates is the one the app trusts (scripts/release-config.sh), or the release
# stops before it builds: installed copies refuse an update signed with any other key, and nothing would say why.
#   SPARKLE_PRIVATE_KEY (CI), or the CRA_SPARKLE_ACCOUNT key in the login keychain. Prints no key.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/release-config.sh
fail() { echo "Update key: $* (docs/cram-releases.md)" >&2; exit 1; }
[ -n "$CRA_UPDATE_PUBLIC_KEY" ] || fail "scripts/release-config.sh has no CRA_UPDATE_PUBLIC_KEY"
if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
  # The secret is the base64 of a 32-byte Ed25519 seed (generate_keys -x). openssl reads it behind PKCS #8's fixed prefix.
  PUBLIC="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | python3 -I -c '
import base64, subprocess, sys
try:
    seed = base64.b64decode(sys.stdin.read().strip(), validate=True)
except ValueError:
    seed = b""
if len(seed) != 32:
    sys.exit("not a 32-byte seed")
der = bytes.fromhex("302e020100300506032b657004220420") + seed
out = subprocess.run(["openssl", "pkey", "-inform", "DER", "-pubout", "-outform", "DER"], input=der, capture_output=True)
if out.returncode or len(out.stdout) != 44:
    sys.exit("openssl cannot read an Ed25519 key")
print(base64.b64encode(out.stdout[-32:]).decode())
')" || fail "SPARKLE_PRIVATE_KEY can't be read"
else
  scripts/fetch-sparkle.sh >/dev/null
  PUBLIC="$(vendor/sparkle/bin/generate_keys --account "$CRA_SPARKLE_ACCOUNT" -p)" ||
    fail "no SPARKLE_PRIVATE_KEY and no \"$CRA_SPARKLE_ACCOUNT\" key in the login keychain"
fi
[ "$PUBLIC" = "$CRA_UPDATE_PUBLIC_KEY" ] || fail "the signing key isn't the one in scripts/release-config.sh"
echo "Update key: matches scripts/release-config.sh"

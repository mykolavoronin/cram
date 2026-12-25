# Where Cram's releases come from and which key signs its updates (docs/cram-releases.md). Sourced by the release
# scripts; scripts/stamp-update-feed.py puts the same values in the app. Everything else about a release is Cra's
# (docs/release.md), so merging a newer Cra never points Cram's updates back at it.
# The engine still comes from crabrowser/cra (scripts/fetch-engine.sh): Cram has no build of its own.
# CraCore's UpdateSource.repository says the same repository (Tests/test_release_config.py).
export CRA_REPO="${CRA_REPO:-mykolavoronin/cram}"
# The public half of the key that signs updates; the private half is the SPARKLE_PRIVATE_KEY secret and the
# CRA_SPARKLE_ACCOUNT key in the login keychain. Installed copies accept only updates this key signed.
export CRA_UPDATE_PUBLIC_KEY="${CRA_UPDATE_PUBLIC_KEY:-pMqy20eFILIvGNiDU6AbCig4/YxsEbK89enKYXn76vA=}"
export CRA_SPARKLE_ACCOUNT="${CRA_SPARKLE_ACCOUNT:-cram}"
# The Stable channel's release, once scripts/promote.sh picks one. Without this file every release is Stable too.
# scripts/stable-version is Cra's own and stays as Cra left it.
export CRA_STABLE_FILE="${CRA_STABLE_FILE:-scripts/cram-stable-version}"

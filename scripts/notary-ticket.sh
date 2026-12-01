#!/bin/bash
set -euo pipefail

artifact=${1:?Provide a signed PKG or DMG.}
profile=${2:?Provide a notarytool keychain profile.}
mkdir -p build/notarization
log_directory=$(mktemp -d build/notarization/submission.XXXXXX)
response="$log_directory/submission.json"

echo "Submitting $artifact to Apple Notary Service."
if xcrun notarytool submit "$artifact" --keychain-profile "$profile" --wait --output-format json > "$response"; then
    cat "$response"
fi
submission_id=$(plutil -extract id raw -o - "$response" 2>/dev/null || true)
status=$(plutil -extract status raw -o - "$response" 2>/dev/null || true)
if [[ -n "$submission_id" ]]; then
    xcrun notarytool log "$submission_id" --keychain-profile "$profile" "$log_directory/notary-log.json" || true
fi
echo "Notarization records: $log_directory"
if [[ "$status" != Accepted ]]; then
    echo "Apple did not accept $artifact. See $log_directory for details." >&2
    exit 1
fi
xcrun stapler staple "$artifact"
xcrun stapler validate "$artifact"

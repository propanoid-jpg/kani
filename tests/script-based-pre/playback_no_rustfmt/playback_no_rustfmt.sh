#!/usr/bin/env bash
# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# Test that concrete playback -Z concrete-playback executes as expected
set -o pipefail
set -o nounset

# Windows puts the bundled rustfmt ahead of PATH. Force an actual
# formatting failure in a private directory without changing the package.
if [[ -n "${KANI_TEST_BUNDLE:-}" ]]; then
    work=$(mktemp -d ./fmt.XXXXXXXX) || exit 1
    cp original.rs "$work/" || exit 1
    cd "$work" || exit 1
    trap 'rm -f original.rs rustfmt.toml modified.rs kani_concrete_playback.exe kani_concrete_playback.pdb; cd .. && rmdir "$work"' EXIT
    printf '%s\n' 'invalid = [' > rustfmt.toml
fi

RS_FILE="modified.rs"
cp original.rs ${RS_FILE}

# override rustfmt binary to make it crash.
export PATH=$(pwd)/bin:$PATH

echo "[TEST] Generate test..."
kani ${RS_FILE} -Z concrete-playback --concrete-playback=inplace

echo "[TEST] Run test..."
kani playback -Z concrete-playback ${RS_FILE} -- kani_concrete_playback

# Cleanup
rm ${RS_FILE}

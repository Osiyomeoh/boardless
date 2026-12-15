#!/bin/bash
# Tests for the run sheet's server (container/boardless-sheet) and the explainer (container/boardless-explain). They
# run in the boardless image with a stub runner and a fake Claude API on 127.0.0.1, so they need Docker and the image
# (boardless setup builds it) but not the SDP, a licence or a key, and they send nothing off the machine.
#   tests/sheet-tests.sh
set -euo pipefail
cd "$(dirname "$0")/.."
IMAGE="${IMAGE:-boardless:24.04}"
# --init, as `boardless sheet` runs it: something has to reap a stopped run's processes.
docker run --rm --init --platform linux/amd64 -v "$PWD:/w:ro" -w /w "$IMAGE" \
    sh -c 'python3 -I tests/test_sheet.py && python3 -I tests/test_explain.py' \
    2> >(grep -v "requested image's platform" >&2)

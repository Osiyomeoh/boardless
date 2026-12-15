#!/bin/bash
# Tests for the run sheet's server (container/boardless-sheet). They run in the boardless image with a stub
# runner, so they need Docker and the image (boardless setup builds it) but not the SDP or a licence.
#   tests/sheet-tests.sh
set -euo pipefail
cd "$(dirname "$0")/.."
IMAGE="${IMAGE:-boardless:24.04}"
# --init, as `boardless sheet` runs it: something has to reap a stopped run's processes.
docker run --rm --init --platform linux/amd64 -v "$PWD:/w:ro" -w /w "$IMAGE" python3 -I tests/test_sheet.py \
    2> >(grep -v "requested image's platform" >&2)

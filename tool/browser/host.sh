#!/bin/sh
cd "$(dirname "$0")/.." || exit 1
export MC_QUEUE="$PWD/exchange"
exec /usr/bin/env node queue.cjs

#!/usr/bin/env bash
set -euo pipefail

if ! command -v solc >/dev/null 2>&1; then
  echo solc is required on PATH >&2
  exit 127
fi

mkdir -p build
solc --version
solc --bin --abi --optimize --output-dir build contracts/SplitMergePositions.sol
echo compiled contracts/SplitMergePositions.sol into build

# splitmerge-positions

Solidity ledger for splitting and merging NFT-style positions. Each position id owns a positive balance, splitting burns one position into child positions, and merging burns several positions into one.

## Quick start

Compile the standalone contract with solc 0.8.20 or newer:

```sh
./scripts/compile.sh
```

Expected output:

```text
solc, the solidity compiler commandline interface
Version: 0.8.20+commit.a1b79de6.Linux.g++
compiled contracts/SplitMergePositions.sol into build/
```

## How it works

`split(id, parts)` requires the caller to own `id` and checks that the balance is at least `parts`. The source position is burned, then `parts` child positions are minted. Any remainder from integer division is assigned one unit at a time to the earliest children, so the child balances always sum to the source balance.

`merge(ids)` requires ownership of every source id, burns each source, and mints one position with the summed balance. Duplicate ids fail because the first burn removes the owner, which keeps batch accounting explicit.

## Options

| Setting | Default | Allowed range | Purpose |
| --- | --- | --- | --- |
| `maxSplitParts` | 16 | 2..64 | Caps children per split |
| `maxMergeBatch` | 32 | 2..128 | Caps sources per merge |
| `paused` | false | true/false | Stops mint, split, and merge |

Admin functions are `mint`, `setMaxSplitParts`, `setMaxMergeBatch`, `setPaused`, and `transferAdmin`.

## Events

The ledger emits `PositionMinted`, `PositionBurned`, `PositionSplit`, `PositionsMerged`, `LimitsChanged`, `PausedChanged`, and `AdminChanged`. Event payloads include ids, owners, balances, and child or source id arrays so indexers can rebuild position history.

## Project layout

- `contracts/SplitMergePositions.sol` — self-contained contract, interface, and math library.
- `scripts/compile.sh` — solc build helper that writes ABI and bytecode to `build/`.
- `docs/gas-storage-notes.md` — storage layout and batch cost notes.
- `docs/deployment-checklist.md` — pre-deploy and post-deploy checks.

## Development & checks

Clone the repository and run the compile helper:

```sh
git clone https://github.com/kontakte2012dimka/splitmerge-positions.git
cd splitmerge-positions
./scripts/compile.sh
```

The CI profile compiles every `.sol` file with `solc --bin --abi`; no package manager or external dependency is required.

## Limits

The contract has no upgrade hook, no transfer of individual position balances, and no off-chain metadata. It is intended as a compact ledger that other contracts can compose with through the `IPositionLedger` read interface.

## License

MIT. See `LICENSE`.

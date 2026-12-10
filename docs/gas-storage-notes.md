# Gas and storage notes

`SplitMergePositions` stores ownership and balances in two mappings keyed by `uint256` id. Each live position costs two storage slots. A split writes one slot pair for every child and clears the source pair; a merge clears one pair per source and writes one pair for the merged position.

## Batch costs

- Merge cost grows linearly with the source count because every source needs an ownership check, a balance read, and a burn.
- Split cost grows linearly with `parts`; `PositionMath.splitAmounts` is pure and returns a memory array.
- `balancesOf` and `ownersOf` are read-only batch helpers and do not write storage.
- The default caps keep loops small enough for ordinary block gas limits.

## Duplicate ids

Passing the same id twice to `merge` fails on the second pass. The first burn deletes the owner, so `_requireOwner` reverts with `UnknownPosition`. This avoids accidental double counting in integrations that assemble id lists from DNS-record-style position groups.

## Event log

`PositionBurned` is emitted before ownership is deleted, preserving the previous owner and balance in the log. Indexers can pair burn events with mint events by id and owner.

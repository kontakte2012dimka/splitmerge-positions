# Deployment checklist

## Before deploy

- Confirm solc version is 0.8.20 or newer.
- Run `./scripts/compile.sh` and keep the ABI with the deployment record.
- Decide initial `maxSplitParts` and `maxMergeBatch` values for the expected batch sizes.
- Verify the admin address is a controlled account, not a throwaway key.
- Review the event schema with the indexer team.

## After deploy

- Read back `admin`, `maxSplitParts`, and `maxMergeBatch`.
- Mint a small test position and split it into two children.
- Merge the children and confirm the resulting balance.
- Check `PositionMinted`, `PositionSplit`, `PositionBurned`, and `PositionsMerged` logs.
- Confirm `paused` is false before opening usage.
- Publish the deployed address and compiler settings.

## Operational limits

Splits and merges are capped to keep loops bounded. Raise caps only after measuring gas on the target chain. The admin can pause state changes but cannot move user-owned positions.

# upside-4-afterimage-transit

## Source Files

Place challenge-provided contract files directly under `source/`.
Do not modify source files — they are read-only for the agent.

## Quick Start

```bash
# 1. Place challenge contracts under source/
# 2. Initialize poc project
cd challenges/upside-4-afterimage-transit


# 3. Run local test
cd poc
forge test --match-test testExploit -vvv

# 4. Broadcast to real RPC
forge script script/Solve.s.sol \
  --rpc-url $RPC_URL \
  --private-key $PRIVATE_KEY \
  --broadcast -vvvv

# 5. Capture flag
curl $FLAG_URL
```

## Notes

See `notes/` for analysis progress.
See `report/solutions.md` for final report (generated after flag capture).

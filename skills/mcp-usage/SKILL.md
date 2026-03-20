# SKILL.md — MCP Usage

## When to Use This Skill

Activate this skill selectively during Phase 2, when static or dynamic analysis
requires on-chain data that is not available in the source files.

Use it when you need to:
- Verify deployed contract bytecode against provided source
- Read live storage slots to understand current contract state
- Query historical transactions to understand how a contract has been used
- Check token balances, allowances, or pool reserves on the target chain
- Simulate a transaction against live state without broadcasting

Do NOT use this skill as a default — activate only when source analysis is insufficient.

---

## Prerequisites

Before using this skill:
- Have `RPC_URL` available (from `.env` populated by `parse_info.py`)
- Have `CONTRACT_ADDRESS` available (from `.env` or `challenge_info.json`)
- Identify the specific on-chain data you need and why source analysis cannot answer it

---

## Use Case 1: Verify Deployed Bytecode

When the challenge deploys contracts whose source may differ from what is provided:

```bash
# Get deployed bytecode
cast code $CONTRACT_ADDRESS --rpc-url $RPC_URL

# Compare with locally compiled bytecode
forge build
cast keccak $(cat out/Vault.sol/Vault.json | jq -r '.deployedBytecode.object')
```

If bytecodes differ, the deployed version may have additional logic not in the provided source.

---

## Use Case 2: Read Storage Slots

When you need to understand the current value of a state variable:

```bash
# Read slot 0 (first state variable)
cast storage $CONTRACT_ADDRESS 0 --rpc-url $RPC_URL

# Read a mapping value: keccak256(abi.encode(key, slot))
cast index address $ATTACKER_ADDRESS 1   # mapping at slot 1, key = attacker address
# Then read that slot:
cast storage $CONTRACT_ADDRESS <computed_slot> --rpc-url $RPC_URL

# Read a packed struct or multiple slots
cast storage $CONTRACT_ADDRESS 0 1 2 --rpc-url $RPC_URL
```

Common cases:
- Verify owner address
- Check if contract is initialized
- Read current balances or shares
- Check reentrancy lock state

---

## Use Case 3: Query Historical Transactions

When you need to understand how the contract was set up or previously used:

```bash
# Get all transactions to a contract
cast logs --address $CONTRACT_ADDRESS --rpc-url $RPC_URL

# Get a specific transaction's trace
cast run $TX_HASH --rpc-url $RPC_URL

# Get transaction receipt
cast receipt $TX_HASH --rpc-url $RPC_URL

# Decode calldata
cast calldata-decode "deposit(uint256,address)" $CALLDATA
```

---

## Use Case 4: Check Balances and Allowances

```bash
# ETH balance
cast balance $CONTRACT_ADDRESS --rpc-url $RPC_URL

# ERC20 balance
cast call $TOKEN_ADDRESS "balanceOf(address)(uint256)" $CONTRACT_ADDRESS --rpc-url $RPC_URL

# ERC20 allowance
cast call $TOKEN_ADDRESS "allowance(address,address)(uint256)" $OWNER $SPENDER --rpc-url $RPC_URL

# AMM pool reserves (Uniswap V2)
cast call $PAIR_ADDRESS "getReserves()(uint112,uint112,uint32)" --rpc-url $RPC_URL
```

---

## Use Case 5: Call View Functions

When you need to see what a view function returns against live state:

```bash
# Call any view function
cast call $CONTRACT_ADDRESS "isSolved()(bool)" --rpc-url $RPC_URL
cast call $CONTRACT_ADDRESS "owner()(address)" --rpc-url $RPC_URL
cast call $CONTRACT_ADDRESS "totalSupply()(uint256)" --rpc-url $RPC_URL
cast call $CONTRACT_ADDRESS "getPrice()(uint256)" --rpc-url $RPC_URL
```

---

## Use Case 6: Simulate Transactions (dry run)

Test how a transaction would execute without broadcasting:

```bash
# Simulate a call
cast call $CONTRACT_ADDRESS \
  "withdraw(uint256)" 1000000000000000000 \
  --from $USER_ADDRESS \
  --rpc-url $RPC_URL

# Full trace of a simulated transaction
cast call $CONTRACT_ADDRESS \
  "attack()" \
  --from $ATTACKER_ADDRESS \
  --rpc-url $RPC_URL \
  --trace
```

---

## Use Case 7: Fork Testing with Live State

When local deployment does not capture necessary state, use Foundry fork mode:

```solidity
function setUp() public {
    // Fork at a specific block for reproducibility
    vm.createSelectFork(
        vm.envString("RPC_URL"),
        block.number  // or a specific block number
    );

    // Contract is already deployed — just get a reference
    challenge = IChallenge(vm.envAddress("CONTRACT_ADDRESS"));
    token = IERC20(vm.envAddress("TOKEN_ADDRESS"));
}

function testExploit() public {
    // Live state is available — check real balances
    uint256 vaultBalance = token.balanceOf(address(challenge));
    console.log("Vault token balance:", vaultBalance);

    vm.startPrank(vm.envAddress("USER_ADDRESS"));
    // exploit...
    vm.stopPrank();

    assertTrue(challenge.isSolved());
}
```

```bash
forge test --match-test testExploit -vvvv \
  --fork-url $RPC_URL
```

---

## Recording MCP Findings

When MCP queries reveal important information, record it in the relevant notes file:

```markdown
## On-Chain Data (from MCP queries)

### Storage slot 0 — owner
Value: 0x000...challenge_deployer_address
Command: cast storage $CONTRACT_ADDRESS 0 --rpc-url $RPC_URL
Relevance: owner is the challenge deployer, not controllable by attacker

### Token balance at block 12345678
Vault balance: 1000000000000000000 (1 ETH equivalent in tokens)
Command: cast call $TOKEN_ADDRESS "balanceOf(address)(uint256)" $VAULT --rpc-url $RPC_URL
Relevance: confirms attack must drain exactly 1e18 tokens to satisfy isSolved()
```

---

## Output

MCP findings should be appended to whichever notes file triggered the query:
- Findings during static analysis → append to `notes/static-findings.md`
- Findings during dynamic analysis → append to `notes/dynamic-test-runs.md`

---

## Quality Checks Before Finishing

- [ ] MCP was only used when source analysis was insufficient
- [ ] All queries are recorded with the exact command and output
- [ ] Findings are linked back to the scenario they were investigating
- [ ] No sensitive data (private keys) was passed to MCP commands
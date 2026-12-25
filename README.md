# OptLottery: Finding and Fixing Smart Contract Bugs with Echidna

Property-based fuzzing of a deliberately flawed Solidity lottery. I wrote 17 properties for
[Echidna](https://github.com/crytic/echidna), used the counterexamples to locate the bugs, and fixed the contract.

| | Original contract | Fixed contract |
|---|---|---|
| Properties that hold | 1 / 17 | **17 / 17** |
| Full Echidna output | [`reports/original.txt`](reports/original.txt) | [`reports/fixed.txt`](reports/fixed.txt) |

Individual project for the Master's course **Security in Software Applications**, Sapienza University of Rome,
A.Y. 2026/27.

## The protocol

OptLottery is an *optimistic* commit–reveal lottery. After `startLottery()`, it goes through five phases, each
starting `period` seconds after the previous one:

| Phase | What happens |
|---|---|
| **Commit** | Each player picks a random 256-bit `x` and submits only `keccak256(x)` |
| **Reveal** | Each player reveals `x`. The contract stores it *without* checking it against the commitment |
| **Complaint** | Anyone can challenge a wrong opening. The contract checks it and flags the player |
| **Resolve** | A flagged player can submit the correct opening and clear the flag |
| **End** | If no complaint is pending, the winner is `revealed[(x1 + … + xn) mod n]` |

Hashes are checked only when someone complains, which saves gas. It also means that the whole protocol relies on the
phase, complaint and closing logic being right.

## What was wrong

| Function | Defect in the original | Caught by | Fix |
|---|---|---|---|
| all | Only the start of a phase is checked, never its end. With no lottery running every timestamp is 0, so every check passes | p01, p03, p06, p09, p11 | Each action is limited to its own time window |
| `commit` | A commitment can be overwritten, so players are not bound to their choice | p02 | One non-zero commitment per address |
| `reveal` | Works without a commitment, and can be repeated: each reveal is an extra ticket | p04, p05, i4 | Requires a commitment and allows one reveal |
| `complain` | The `if` has an empty body (`{}`), so honest players get flagged too | p07 | Flag and counter moved inside the `if` |
| `complain` | Addresses that never revealed can be flagged, and the same one can be flagged repeatedly | p08, i1 | Target must have revealed and not be flagged yet |
| `resolve` | Callable by players who were never flagged, which corrupts the complaint counter | p10, i1 | Only flagged players can resolve |
| `endLottery` | A winner is declared even with pending complaints | p12 | Winner is set only if `compCount == 0` |
| `endLottery` | The sum of the values can overflow, and with no players it computes `% 0`. Both revert and lock the lottery forever | p13 | `addmod`, and the empty round is handled |
| `endLottery` | Data from one round leaks into the next | i2 | Full reset of the round state |

Two design choices in the fix:

- **Unresolved complaints close the round without a winner** instead of reverting. Otherwise one dishonest player who
  never resolves could lock the contract forever.
- **`addmod` instead of `unchecked` addition.** An unchecked sum would not revert, but it could pick a different winner
  from the one given by the formula.

<details>
<summary><b>The original contract</b> (course material, provided with the assignment)</summary>

```solidity
pragma solidity ^0.8.22;
// SPDX-License-Identifier: UNLICENSED

contract OptLottery {
mapping (address => bytes32) commits;
mapping (address => uint) reveals;
mapping (address => bool) complaints;
uint256 compCount;
address[] revealed;

uint256 startTime;
uint256 revealTime;
uint256 complainTime;
uint256 resolveTime;
uint256 endTime;
uint256 period;
address winner;

// Initialize the contract with the lottery period.
 constructor(uint p) {
  period = p;
  startTime = 0;
  endTime = 0;
  complainTime = 0;
  compCount = 0;
 } 


//If the lottery has not started, anyone can invoke a new lottery.
function startLottery() public {
  require (startTime == 0);
  //startTime current time. Users send their committed value
  startTime = block.timestamp;
  //revealTime  time for revealing. User reveal their value
  revealTime = startTime+period;
  //complainTime  time for complaining. User complains if some opening is invalid
  complainTime = revealTime+period;
  //resolveTime  time for resolving compalaints. User provide the correct value
  resolveTime = complainTime+period;
  //endTime a winner can be computed
  endTime = resolveTime+period;
}

//A user send his own commitment. 
function commit(bytes32 y) public {
  require(block.timestamp >= startTime);
  commits[msg.sender] = y;
}

//A  user who sent his own commitment, sends the revealing value.
function reveal(uint256 rev) public {
  require(block.timestamp >= revealTime);
  revealed.push(msg.sender);
  reveals[msg.sender] = uint(rev);
  
}

//Any blockchain user can file a complaint w.r.t. a fake opening
function complain(address usr) public {
  require(block.timestamp >= complainTime);
  uint rev = reveals[usr];
  if (keccak256(abi.encode(rev))!=commits[usr]) {}
    complaints[usr] = true;
    compCount++;
}

//A user in the complaint list can provide a correct opening
function resolve(uint rev) public {
  require(block.timestamp >= resolveTime);
  if (keccak256(abi.encode(rev))==commits[msg.sender]) {
    complaints[msg.sender] = false;
    reveals[msg.sender] = rev;
    compCount--;
  }
}

//Ends the lottery and computes the winner. If complaints are not resolved, the winner is not declared
function endLottery() public {
  require(block.timestamp >= endTime);
  uint total = 0;
  for (uint i = 0; i < revealed.length; i++)
    total+= reveals[revealed[i]];
  winner = revealed[total%revealed.length];
  startTime = 0;
  revealTime=0;
  endTime = 0;
}

}
```

</details>

## The properties

All of them are written as assertions. `p` properties try an action and check the outcome, `i` properties are
invariants that must hold in every reachable state.

| ID | Property | Original | Fixed |
|---|---|---|---|
| p01 | Commit only in the commit phase | ✗ | ✓ |
| p02 | One commitment per player | ✗ | ✓ |
| p03 | Reveal only in the reveal phase | ✗ | ✓ |
| p04 | Reveal only after a commitment | ✗ | ✓ |
| p05 | One reveal per player | ✗ | ✓ |
| p06 | Complain only in the complaint phase | ✗ | ✓ |
| p07 | A player with a correct opening cannot be flagged | ✗ | ✓ |
| p08 | A player who never revealed cannot be flagged | ✗ | ✓ |
| p09 | Resolve only in the resolve phase | ✗ | ✓ |
| p10 | Only a flagged player can resolve | ✗ | ✓ |
| p11 | The lottery ends only in the end phase | ✗ | ✓ |
| p12 | No winner while complaints are pending | ✗ | ✓ |
| p13 | In the end phase the lottery can always be closed | ✗ | ✓ |
| i1 | `compCount` equals the number of flagged players | ✗ | ✓ |
| i2 | No round data survives the end of a lottery | ✗ | ✓ |
| i3 | Phase times are in the right order | ✓ | ✓ |
| i4 | No player appears twice in `revealed` | ✗ | ✓ |

## How the harness works

- **It inherits from the contract** (`OptLotteryTest is OptLottery`), so it can read internal state without changing the
  code under test.
- **Three `Player` contracts** act as participants with their own addresses.
- **Wrappers for the honest path.** A random commitment and a random reveal never match, so the fuzzer alone would never
  play a valid round. The `act_*` functions take a random `x`, commit its hash and reuse the same `x` in the reveal.
  `act_revealWrong` submits wrong openings on purpose.
- **Short time steps.** Each phase lasts 20 seconds and `maxTimeDelay` is 3. With Echidna's default delay, a single
  transaction could skip every phase, and many properties would pass without really being tested.

## Run it

Requires Echidna, Slither and `solc` 0.8.22 (Linux, or WSL2 on Windows).

```bash
pipx install slither-analyzer && pipx install crytic-compile && pipx install solc-select
solc-select install 0.8.22 && solc-select use 0.8.22
# Echidna: https://github.com/crytic/echidna/releases

git clone https://github.com/f1anatriello/optlottery-echidna.git
cd optlottery-echidna/contracts
echidna HarnessOptLottery.sol --contract OptLotteryTest --config ../echidna.yaml
```

To reproduce the failures, replace `contracts/OptLottery.sol` with the original contract above: the same harness
compiles against both versions.

To test one phase at a time, use a config from `phases/`, for example `--config ../phases/commit.yaml`. To read only
one phase of a saved report, run `bash phase.sh reports/original.txt commit` from the repository root.

## Limits

- Fuzzing finds counterexamples, it does not prove their absence. Each run here is 50,000 transactions.
- **Successful resolutions are not exercised.** The harness checks who can call `resolve` and when, but it never plays a
  flagged player who submits the correct opening, so that branch is not covered.
- Commitments are not tied to the sender, so a player can copy someone else's and reveal the same value after them.
  Hashing the address together with `x` would prevent it, but it changes the protocol.
- The last player to reveal already knows the other values and can choose not to reveal. This is inherent to
  commit–reveal without deposits.
- `endLottery` loops over all participants, so a very large round could run out of gas.

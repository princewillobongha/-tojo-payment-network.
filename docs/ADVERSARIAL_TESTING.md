# TOJO Adversarial Security Testing

## Purpose

This document records the adversarial test suite added for the Base-only prototype. These tests are regression checks, not an independent audit and not proof that the contract is safe for real funds.

## Automated scenarios

The Foundry suite in `test/TOJOEscrowAdversarial.t.sol` exercises:

- Appeal outcome changes: the appellant's bond is returned when the appeal changes the provisional result.
- Appeal outcome confirmation: the bond is paid to the other party when the appeal leaves the result unchanged.
- Appeal authorization: only the party who lost the provisional decision can appeal.
- Appeal timing: appeals after the appeal window are rejected.
- Recusal: a recusal clears a provisional decision and requires both parties to approve the same replacement arbitrator pair.
- Replacement integrity: mismatched replacement pairs are rejected, and a replaced arbitrator cannot decide the case.
- Recusal liveness guard: the remaining old arbitrator cannot bypass the mutual replacement process.
- Delivery deadline boundary: delivery is accepted at the exact deadline and rejected after it.
- Fee-on-transfer behavior: funding with a fee-on-transfer token is rejected because the escrow receives less than the committed principal.
- Callback/reentrancy attempt: a token callback attempting to re-enter during funding cannot confirm receipt or change the funded state.
- Terminal-state replay: delivery and receipt confirmation cannot release the same escrow twice.
- Unauthorized dispute action: a non-party/non-arbitrator cannot submit a decision or move escrow principal.

## How to run

```sh
forge test --match-path 'test/*Adversarial*.t.sol' -vvv
forge test --fuzz-runs 1000 -vv
forge test --match-path 'test/*Invariant*.t.sol' -vvv
```

The GitHub Actions workflow also runs the complete test suite, the extended fuzz stage, invariant tests and the Solidity build.

## Important limitations and next review targets

The mock tests do not establish safety against every token implementation or every EVM adversary. An independent reviewer should still assess:

1. Malicious tokens with arbitrary callbacks, false return values, rebasing, blacklisting, pausing, upgradeability and balance manipulation.
2. Fee-on-transfer behavior on both inbound and outbound transfers. The funding check detects short receipt, but the configured token must still be independently vetted.
3. Appeal-bond solvency and accounting across multiple concurrent escrows and unusual token behavior.
4. Arbitrator unavailability after an appeal is filed, party refusal to approve replacements, and the resulting locked-fund liveness risk.
5. Registry-owner compromise, multisig configuration, ownership transfer and arbitrator profile governance.
6. Timestamp boundary conditions, integer limits, storage/state transition coverage and denial-of-service through reverting external token calls.
7. Compiler, dependency, deployment-script and chain-specific assumptions.

## Release gate

Passing these tests is only one engineering gate. Keep the project on testnet. Do not accept real funds or deploy to mainnet until an independent audit has reviewed the exact release commit and deployed configuration, all critical/high findings have been resolved and retested, and legal and operational readiness has been established.

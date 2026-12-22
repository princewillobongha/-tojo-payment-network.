# TOJO Independent Security Review Package

## Scope

The independent reviewer should examine, at minimum:

- src/TOJOEscrow.sol
- src/TOJOArbitratorRegistry.sol
- src/interfaces/ITOJOArbitratorRegistry.sol
- script/Deploy.s.sol
- all tests under test/, including test/TOJOEscrowAdversarial.t.sol
- deployment configuration and governance documents

## Critical properties to verify

1. Escrow principal is fully collateralized until a valid terminal transition.
2. Normal release requires both buyer receipt confirmation and seller delivery confirmation.
3. Only the buyer can reclaim funds after the delivery deadline when neither party has confirmed.
4. A funded dispute cannot be settled by an unauthorized party or bypass the appeal/replacement rules.
5. A provisional decision does not transfer principal before the appeal window closes or a valid appeal is decided.
6. Appeal bonds are accounted for and paid to the correct party under both changed and unchanged outcomes.
7. Reentrancy, callback tokens, fee-on-transfer tokens, rebasing tokens and malicious token behavior cannot drain or desynchronize funds.
8. Registry administration cannot transfer escrow principal or change the immutable supported token.
9. Recusal, replacement, backup timing and appeal transitions cannot produce double settlement or unauthorized settlement.
10. Integer bounds, timestamp boundaries, zero addresses and unusual ERC-20 return behavior are handled safely.

## Adversarial regression scenarios

The test suite includes mock-based scenarios for:

- Appeal bond return when an appeal changes the outcome.
- Appeal bond transfer to the opposing party when an appeal preserves the outcome.
- Appeal authorization and expiry.
- Provisional-decision clearing on recusal, mutual replacement agreement and rejection of stale arbitrator decisions.
- Delivery at the exact deadline versus after the deadline.
- Rejection of inbound fee-on-transfer tokens when the escrow receives less than the agreed amount.
- A callback token attempting to re-enter during funding.
- Repeated release attempts after a terminal state.
- Unauthorized dispute decision attempts.

The tests are not exhaustive. The reviewer must independently design attacks and assess malicious token behavior, multiple simultaneous escrows, aggregate bond accounting, stateful sequences, denial of service and liveness risks.

## Known trust assumptions and unresolved questions

- The supported token is selected once at deployment. Review its issuer, upgrade/admin powers, freeze/blacklist behavior, depeg risk and chain-specific contract address.
- The registry owner is powerful. Production must use an independently verified, appropriately configured multisig.
- Arbitrator identity, qualification, independence and case evidence are off-chain assertions. Hashes do not prove authenticity.
- The contract cannot verify physical delivery or the truth of evidence.
- If arbitrators fail to act or the parties cannot agree on a replacement, funds may remain locked. No automatic payout is intentionally provided.
- The appeal process uses a fixed 2% bond and a three-day window. Assess consumer fairness, proportionality, accessibility, token decimals and local law.
- There is no production emergency recovery, funded-case unilateral replacement, or appeal beyond the single on-chain appeal.
- Review denial-of-service risks, including a party refusing replacement approval and an arbitrator becoming unavailable after an appeal is filed.

## Required reviewer deliverables

- Written threat model and architecture review.
- Manual code review and automated static analysis.
- Fuzzing and invariant results, including reproducible seeds for findings.
- Exploit demonstrations for confirmed vulnerabilities.
- Severity-ranked findings with impact, likelihood and remediation.
- Retest report confirming fixes.
- Explicit statement of reviewed commit hash, compiler version, dependencies and deployment assumptions.

## Audit status

No independent audit has been commissioned or completed by this repository update. Passing CI is not an audit. Do not accept real funds or deploy to mainnet until critical/high findings are resolved and the final deployed bytecode and configuration have been reviewed.

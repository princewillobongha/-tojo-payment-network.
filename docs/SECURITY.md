# TOJO Security Notes

## Status

Experimental prototype. No independent audit has been performed. Never use real funds.

## Current controls

- User-controlled wallets; no seed phrase or private-key collection.
- OpenZeppelin SafeERC20 and ReentrancyGuard.
- Exact inbound token amount required; fee-on-transfer behavior is rejected.
- State updated before outbound token transfers.
- Primary and backup arbitrator addresses are fixed when escrow is created and must be distinct from buyer, seller and each other.
- Only the buyer and seller can submit evidence hashes while a dispute is open; evidence contents stay off-chain.
- Primary arbitrator can decide immediately. Backup arbitrator can decide only after the seven-day primary response window.
- The refund-after-deadline path is permissionless to neither side: only the buyer can call it, and no seller consent is required when the deadline passed before either party confirmed.

## Known limitations

1. Primary and backup arbitrators are trusted and could collude, be malicious, unavailable or compromised. If both fail to act, funds can remain locked; there is no appeal or automatic timeout settlement.
2. The backup arbitrator's seven-day delay is a fixed prototype policy, not a proven optimal dispute service level.
3. Delivery and receipt are off-chain facts; the two on-chain confirmations are statements by the parties, not independent proof.
4. Evidence hashes do not prove evidence authenticity or correctness. Evidence storage, access controls, privacy, retention and review procedures must be designed off-chain.
5. Arbitrary ERC-20s may be malicious, upgradeable, pausable, rebasing or incompatible. Production needs a strict allowlist.
6. No buyer cancellation before delivery, protocol fee, arbitration compensation, pause/emergency governance or appeal path.
7. Milestone and split payments are not implemented.
8. Monitoring, alerting, incident response and reconciliation are not implemented.
9. Payments, stablecoins, custody and sanctions rules vary by jurisdiction; obtain qualified legal advice before operating.

## Required before real-money launch

- Unit, fuzz and invariant testing.
- Independent audit and remediation.
- Threat model covering access control, state transitions, token behavior and economic attacks.
- Monitored public testnet period.
- Clear frontend signing, asset and fee disclosures.
- Legal/regulatory review for each launch jurisdiction.
- Incident response, monitoring and governance policies.

Do not deploy this prototype to mainnet or invite real deposits.

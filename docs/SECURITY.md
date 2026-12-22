# TOJO Security Notes

## Status

Experimental prototype. No independent audit has been performed. Never use real funds.

## Current controls

- User-controlled wallets; no seed phrase or private-key collection.
- OpenZeppelin SafeERC20 and ReentrancyGuard.
- Exact inbound token amount required; fee-on-transfer behavior is rejected.
- State updated before outbound token transfers.
- Arbitrator address is explicitly selected when escrow is created.

## Known limitations

1. Arbitrator is trusted and could be malicious, unavailable or compromised.
2. Delivery is an off-chain fact; markDelivered is only a seller assertion.
3. Arbitrary ERC-20s may be malicious, upgradeable, pausable, rebasing or incompatible. Production needs a strict allowlist.
4. No buyer cancellation before delivery, protocol fee, arbitration compensation, pause/emergency governance or appeal path.
5. Milestone and split payments are not implemented.
6. Monitoring, alerting, incident response and reconciliation are not implemented.
7. Payments, stablecoins, custody and sanctions rules vary by jurisdiction; obtain qualified legal advice before operating.

## Required before real-money launch

- Unit, fuzz and invariant testing.
- Independent audit and remediation.
- Threat model covering access control, state transitions, token behavior and economic attacks.
- Monitored public testnet period.
- Clear frontend signing, asset and fee disclosures.
- Legal/regulatory review for each launch jurisdiction.
- Incident response, monitoring and governance policies.

Do not deploy this prototype to mainnet or invite real deposits.

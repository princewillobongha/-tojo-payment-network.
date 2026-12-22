# TOJO Architecture

## Initial milestone

The first milestone is a non-custodial ERC-20 escrow prototype on Base Sepolia. Buyer approves and funds an escrow; seller marks delivery; buyer confirms, disputes, or allows the review window to expire. If seller does not mark delivery by the deadline, buyer can reclaim funds.

## Planned modules

- Milestone escrow with staged acceptance and release.
- Split settlement with explicit recipient shares and rounding rules.
- Payment requests and invoices.
- Wallet-connected web client.
- Event indexing, receipts and notifications.

## Trust boundaries

Wallets sign transactions; TOJO must never collect seed phrases or private keys. Contracts enforce on-chain balances and state transitions. Seller delivery declarations and off-chain dispute evidence are not independently verified by the chain. A database may index events and store metadata, but is not the source of truth for settlement. Arbitrators are trusted parties in this prototype.

## Asset strategy

The prototype accepts an ERC-20 address. Any future frontend/deployment must restrict supported assets to an explicitly configured allowlist and verify token contracts. Token symbols are not proof of authenticity.

## Excluded from this milestone

No native TOJO token, fiat custody, card processing, lending, yield, bridges or mainnet deployment.

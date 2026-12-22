# TOJO Payment Network

TOJO is a proposed non-custodial programmable payment platform focused on escrow, milestone settlement, split payments and cross-border transfers.

## Current milestone

This repository contains an experimental ERC-20 escrow prototype for Base Sepolia testnet. The buyer first proposes the exact payment terms and names a primary and backup arbitrator. The seller must accept that proposal before the buyer can fund it; no funds move while a proposal is awaiting acceptance. The proposal can be cancelled by the buyer or expired if it is not funded in time. Once funded, payment release requires two independent on-chain confirmations: the buyer confirms product receipt and the seller confirms delivery. Either may confirm first, but neither confirmation alone releases funds. A dispute keeps funds locked while the primary (or backup after seven days) submits a provisional decision. The losing party can file one appeal within three days using a 2% bond, heard by the other arbitrator. Unappealed decisions can be finalized after the appeal window. Either arbitrator may recuse; both parties must approve the same active replacement pair. No automatic deadlock payout exists. Both arbitrators must be active in TOJO's curated registry, and the seller must approve their exact addresses before funding. Buyer silence never causes automatic release. If the seller misses the delivery deadline before either party confirms, the buyer can reclaim the funds. If only one party has confirmed, either party can escalate to arbitration rather than leaving the escrow without an exit path. This code is not audited and is not suitable for real funds.

## Arbitration governance\n\nTOJO's registry is intended for vetted, independent arbitrators. Admission requires identity and competence checks, conflict disclosures, a code of conduct and published service expectations. The on-chain registry records active status and a profile hash; verification records and case evidence remain off-chain. Registry ownership is a critical trust role and should be held by a publicly disclosed multisig before production. See [Arbitration and Security Policy](docs/SECURITY.md). The prototype implements a single appeal, recusal and mutually approved replacement; deadlocks intentionally remain locked rather than auto-paying either side.\n\n## Planned modules

- TOJO Escrow: seller-approved payment terms and arbitrators before funding, mutual buyer/seller confirmation, dispute handling and deadline-based buyer refunds.
- TOJO Milestones: staged payments released as milestones are accepted.
- TOJO Split Payments: one payment distributed to multiple recipients.
- TOJO Wallet experience: connect an existing self-custody wallet; TOJO never collects private keys.
- TOJO Business: payment links, invoices and merchant workflows.
- TOJO Global: stablecoin cross-border flows, subject to supported jurisdictions and compliance requirements.

## Stack direction

Solidity 0.8.24, OpenZeppelin Contracts, Foundry, Base Sepolia for early testing. A React/Next.js wallet-connected client will follow after contract behavior is tested.

## Local development

Install Foundry and OpenZeppelin Contracts, then run:

    forge install OpenZeppelin/openzeppelin-contracts
    forge install foundry-rs/forge-std
    forge test
    forge build

## Safety

Experimental code only. Do not deposit real funds or deploy to mainnet. Before production: independent audits, fuzz/invariant testing, dispute governance, legal/regulatory review, monitoring and incident response are required. A blockchain cannot independently verify physical delivery or receipt.

No native TOJO token is being launched in this milestone; the prototype uses an ERC-20 payment asset interface instead of introducing a speculative token.

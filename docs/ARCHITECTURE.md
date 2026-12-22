# TOJO Architecture

## Initial milestone

The first milestone is a non-custodial ERC-20 escrow prototype for Base Sepolia. The buyer proposes the seller, asset, amount, delivery deadline, review period, primary arbitrator and backup arbitrator. Both arbitrators must be active in the TOJO registry. The seller must accept the exact terms and arbitrator addresses before the buyer can fund. No funds move while a proposal is awaiting acceptance. The buyer can cancel an unfunded proposal, and anyone can expire it after its proposal window closes.

Once funded, the buyer's Product Received confirmation and seller's Order Delivered confirmation are independent and may arrive in either order. Funds are released to the seller only after both confirmations. If only one party confirms, funds remain locked. If the seller misses the delivery deadline before either party confirms, the buyer can reclaim the funds. If either party has confirmed but the other has not, a dispute can be opened under the timing rules.

## Arbitrator registry and governance

- TOJO maintains a curated registry of arbitrator wallet addresses.
- A governance owner registers, suspends, reactivates and updates profile hashes. Ownership transfer is two-step.
- Production registry ownership must be a publicly disclosed multisig governance group, not a single operator's personal wallet.
- Identity, competence, jurisdiction, conflict disclosures, conduct agreement and contact details are verified off-chain before registration.
- The on-chain profile hash commits to an off-chain profile/policy record; it does not prove identity, qualifications or impartiality.
- Both primary and backup arbitrators must be active at proposal, seller acceptance and buyer funding.
- Seller must accept the same arbitrator addresses the buyer proposed.
- Suspension prevents selection in new or not-yet-funded proposals. A suspension after funding does not invalidate that existing case, avoiding an administrative action that strands locked funds.
- Buyer and seller must receive access to arbitrator profiles, jurisdiction, expertise, languages, fee disclosure and conflict declarations before accepting.
- An arbitrator with a case-specific conflict must recuse. Either assigned arbitrator can recuse during a dispute; both parties must approve the same active replacement pair.
- Registry governance must publish changes, reasons, complaints process and aggregate performance measures.

## Arbitrator case procedure

1. Either party opens a dispute only when permitted by the escrow state and timing rules.
2. Funds remain locked while the dispute is open.
3. Both parties receive equal access to the case process and deadlines.
4. Evidence is stored off-chain with privacy controls; each party can anchor an evidence-bundle hash on-chain.
5. Arbitrator reviews agreed terms, transaction history, delivery/receipt evidence and both parties' responses.
6. Arbitrator provides a reasoned decision and discloses conflicts.
7. Primary submits a provisional decision; backup may submit after seven days if primary has not acted.
8. The losing party has one three-day appeal window with a 2% bond, heard by the other arbitrator.
9. An unappealed provisional decision can be finalized after three days. There is no automatic deadlock payout.

The prototype implements one appeal, a 2% appeal bond, arbitrator recusal and mutually approved replacement. It intentionally does not auto-settle if both arbitrators fail to act or the parties cannot agree on replacements; funds can remain locked. These mechanisms still require independent security and jurisdiction-specific legal review.

## Mutual confirmation and dispute state

- Buyer confirms receipt first: funds remain locked until seller marks delivery.
- Seller marks delivery first: funds remain locked until buyer confirms receipt.
- Both confirm: contract releases payment to seller.
- A dispute opens: funds remain locked until an arbitrator resolves.
- Seller misses delivery deadline before either confirmation: buyer may reclaim funds.
- Buyer confirms first and seller misses delivery deadline: seller may escalate to arbitration after the deadline; buyer's confirmation is relevant evidence but does not itself release payment.
- Seller does not receive automatic payment because buyer is silent.
- Primary submits a provisional decision; backup can submit after seven days from dispute opening if primary has not acted. The losing party may file one appeal within three days with a 2% bond; the other arbitrator decides it.
- Actual evidence remains off-chain; hashes are integrity commitments, not proof of truth or authenticity.

## Supported token boundary\n\nEach escrow deployment is permanently bound to one supported ERC-20 address selected at deployment. A caller cannot choose an arbitrary token per escrow. The deployment script requires the configured token address to contain contract code. This does not establish that the token is safe, stable, redeemable or appropriate; the token issuer, admin powers, freeze/blacklist behavior and chain-specific address must be reviewed before deployment.\n\n## Planned modules

- Milestone escrow with staged acceptance and release.
- Split settlement with explicit recipient shares and rounding rules.
- Payment requests and invoices.
- Wallet-connected web client.
- Event indexing, receipts and notifications.
- Arbitration case portal with secure evidence access, response deadlines, conflict disclosures, complaints and case audit trail.

## Trust boundaries

Wallets sign transactions; TOJO must never collect seed phrases or private keys. Contracts enforce on-chain balances and state transitions. Seller delivery declarations and buyer receipt confirmations are statements by those parties, not independent proof of physical delivery. A database may index events and store metadata, but is not the source of truth for settlement. The registry owner controls eligibility for new arbitrators and is therefore a critical governance trust boundary.

## Asset strategy

The prototype accepts an ERC-20 address. Any future frontend/deployment must restrict supported assets to an explicitly configured allowlist and verify token contracts. Token symbols are not proof of authenticity.

## Excluded from this milestone

No native TOJO token, fiat custody, card processing, lending, yield, bridges or mainnet deployment.

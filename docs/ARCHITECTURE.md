# TOJO Architecture

## Initial milestone

The first milestone is a non-custodial ERC-20 escrow prototype on Base Sepolia. The buyer first proposes the amount, token, delivery deadline, review period, seller, primary arbitrator and backup arbitrator. The seller must accept that exact proposal before the buyer can fund it. The contract moves no funds while the proposal is awaiting acceptance. The buyer can cancel an unfunded proposal, and anyone can expire it after its acceptance/funding window closes. Once accepted, only the buyer can fund the exact proposed amount. The buyer's "Product Received" confirmation and the seller's "Order Delivered" confirmation are independent and may arrive in either order. Funds are released to the seller only after both on-chain confirmations are recorded.

If only one party confirms, funds remain in the contract. If the seller does not mark delivery by the delivery deadline and the buyer has not confirmed receipt, the buyer can reclaim the funds. If either party has confirmed but the other has not, a dispute can be opened under the applicable timing rules. Both parties can submit evidence hashes while the dispute is open; the actual evidence remains off-chain. The primary arbitrator can decide immediately. If the primary has not resolved the dispute after seven days, the separately named backup arbitrator may decide. There is no automatic release or automatic timeout settlement.

## Seller approval before funding\n\n- Buyer proposes the complete escrow terms and both arbitrator addresses.\n- Only the named seller can accept; acceptance applies to the exact terms and arbitrators in the proposal.\n- Buyer cannot fund before seller acceptance. Funding pulls the exact agreed amount and asset.\n- Buyer can cancel at any time before funding. An un-funded proposal can also be expired after its proposal window.\n- Neither party can change the arbitrator addresses or payment terms after proposal; a changed deal requires a new proposal and fresh seller acceptance.\n- This is mutual approval by buyer and seller, not proof that an arbitrator is independent. Arbitrator conflicts, selection governance and appeal policy still need production design.\n\n## Mutual confirmation state

- Buyer confirms receipt first: funds remain locked until seller marks delivery.
- Seller marks delivery first: funds remain locked until buyer confirms receipt.
- Both confirm: the contract releases payment to the seller.
- A dispute is opened: funds remain locked until the arbitrator resolves it.
- Seller misses delivery deadline before either confirmation: buyer may reclaim funds.
- One party confirms but the other does not: funds remain locked and either party can seek arbitration.
- Buyer does not respond during review period: seller may escalate to arbitration; silence never triggers automatic payment release.
- Dispute evidence: each party can anchor an evidence bundle using a hash; private documents are stored off-chain.
- Primary arbitrator: can resolve the dispute at any time.
- Backup arbitrator: can resolve only after seven days from dispute opening if the primary has not already resolved it.
- If both arbitrators fail to act: funds remain locked until a valid resolution; the prototype has no forced timeout settlement.

## Planned modules

- Milestone escrow with staged acceptance and release.
- Split settlement with explicit recipient shares and rounding rules.
- Payment requests and invoices.
- Wallet-connected web client.
- Event indexing, receipts and notifications.

## Trust boundaries

Wallets sign transactions; TOJO must never collect seed phrases or private keys. Contracts enforce on-chain balances and state transitions. Seller delivery declarations and buyer receipt confirmations are on-chain statements by those parties, not independent proof of physical delivery. A database may index events and store metadata, but is not the source of truth for settlement. Arbitrators are trusted parties in this prototype.

## Asset strategy

The prototype accepts an ERC-20 address. Any future frontend/deployment must restrict supported assets to an explicitly configured allowlist and verify token contracts. Token symbols are not proof of authenticity.

## Excluded from this milestone

No native TOJO token, fiat custody, card processing, lending, yield, bridges or mainnet deployment.

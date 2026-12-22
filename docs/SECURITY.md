# TOJO Security and Arbitration Governance

## Status

Experimental testnet prototype only. No independent security audit has been performed. Never use real funds.

## Arbitrator qualification policy

TOJO should admit only individuals or organisations that complete a documented review. The review should include:

1. **Identity and organisation verification:** Verify legal identity, beneficial ownership where applicable, operating jurisdiction and a reliable contact channel. Publish only information that the arbitrator has consented to disclose.
2. **Relevant competence:** Assess experience in consumer disputes, e-commerce, payment operations, contract interpretation, mediation or adjudication. Require training on TOJO's rules and evidence process.
3. **Independence and conflicts:** Require initial and ongoing disclosure of relationships with buyers, sellers, affiliates, competitors and other parties to a dispute. An arbitrator must recuse themselves when impartiality could reasonably be questioned.
4. **Operational reliability:** Confirm secure wallet control, continuity arrangements, response capacity and ability to meet published service windows.
5. **Terms and accountability:** Require acceptance of a public code of conduct, reasoned written decisions, confidentiality/data-handling rules, complaint review and sanctions for misconduct.

TOJO's registry approval is an eligibility check, not a guarantee that every decision is correct or that an arbitrator is legally licensed in every jurisdiction. Legal requirements differ by jurisdiction and must be checked before launch.

## Registry governance

- The on-chain registry admits, suspends and reactivates arbitrator wallet addresses and stores a hash commitment to their profile/policy record.
- Identity documents, qualifications, conflict disclosures and detailed case records remain off-chain in a privacy-controlled system. The hash is an integrity reference, not proof that the underlying claims are true.
- Registry ownership is powerful. Production ownership should be held by a disclosed, independent multisignature governance group with documented membership, threshold, succession and public change notices. Do not use a single operator's everyday wallet.
- Registering or suspending an arbitrator must emit an on-chain event and have a corresponding public governance record and reason.
- A suspended arbitrator cannot be selected for a new proposal. Suspension does not silently invalidate an arbitrator already accepted in a funded escrow; that existing case remains resolvable so funds are not stranded by an administrative status change. A separate, transparent emergency replacement process is needed for compromised or unavailable arbitrators.
- New proposals, seller acceptance and buyer funding each re-check that both selected arbitrators are active. If either is suspended before funding, the parties must create and mutually accept a new proposal.

## Selection and conflict rules

- Buyer proposes a primary and backup arbitrator from the active registry.
- Seller sees the arbitrators' public profiles and conflict declarations and must accept the exact addresses and transaction terms before funding.
- Either party can reject the proposed arbitrators before funding. The buyer must submit a new proposal; no funds are locked by rejection.
- The primary and backup must be different wallets and neither may be the buyer or seller.
- Before reviewing evidence, each arbitrator must disclose any case-specific conflict. If a conflict exists, the arbitrator must recuse. The contract implements on-chain recusal and replacement: either assigned arbitrator may recuse during a dispute, which voids any provisional decision. Both buyer and seller must approve the exact same replacement primary/backup pair from the active registry. A replacement cannot be installed by one party alone.
- No arbitrator should accept gifts, side payments, instructions or contingent compensation from either party. Any permitted fixed fee must be disclosed before acceptance and must not depend on who wins.

## Case procedure and decision standard

1. The contract locks the escrow after the seller accepts the proposed terms and the buyer funds it.
2. A dispute can be opened only under the contract's confirmation and timing rules. Funds remain locked.
3. Both parties receive the same case reference, submission deadline and evidence requirements in the off-chain case portal.
4. Evidence should be relevant, time-stamped where possible, attributable to its source and shared with both parties. Personal data should be minimized and access controlled.
5. Each party must have a fair opportunity to respond. The arbitrator must assess the agreed order terms, transaction records, delivery/receipt evidence and applicable published rules.
6. The arbitrator issues a reasoned decision stating the facts relied on, rule applied, outcome and any disclosed conflict/recusal.
7. The primary may submit a provisional first-instance decision. If the primary has not decided within seven days after the dispute opens, the backup may submit the provisional decision. If either arbitrator recuses, both parties must approve a fresh active pair before a decision can be submitted.
8. The losing party may file one appeal within three days by posting a bond equal to 2% of the escrow amount (minimum one token base unit). The other arbitrator hears the appeal and issues the final outcome. If the appeal changes the outcome, the bond is returned to the appellant; otherwise it is paid to the other party.
9. If no appeal is filed, anyone may finalize the provisional outcome after the three-day appeal window. Funds remain locked during this period.
10. A final decision sends the escrow amount either to the seller or back to the buyer. The contract prevents a second resolution after final settlement.

The seven-day backup delay is a prototype service window, not a legal standard. Production should publish case deadlines, extensions, holiday rules, evidence formats, translation arrangements and notification obligations.

## Accountability and complaints

- Publish an arbitrator directory with verified identity/organisation, jurisdiction, competence areas, languages, service levels, fee disclosures and current status.
- Publish aggregate performance measures: acceptance rate, median/95th-percentile response time, overdue cases, recusal rate, upheld complaints and suspension history. Protect case confidentiality and avoid misleading league tables.
- Preserve case records, decision rationales, conflict disclosures and complaint outcomes under a published retention schedule.
- Provide a complaint channel for procedural misconduct, undisclosed conflicts, bribery, privacy breaches, failure to act or wallet compromise.
- An independent governance panel should review complaints, allow the arbitrator to respond, publish a reasoned outcome where lawful, and impose proportionate warnings, retraining, suspension or removal.
- Provide an emergency key-compromise procedure. A registry suspension blocks new cases but does not itself resolve existing disputes.
- Do not reward arbitrators based on the proportion of cases won by buyers or sellers.

## Appeals and deadlock: production requirement

The prototype now has a single appeal, provisional decision window, appeal bond, arbitrator recusal and mutually approved replacement. It deliberately has no automatic timeout settlement if both arbitrators fail to act or the parties cannot agree on replacements. This avoids automatically sending disputed funds to either side. In that deadlock, funds remain locked until both parties approve an active replacement panel or otherwise resolve the matter under an externally agreed lawful process. A production service must provide escalation, communications and legally reviewed dispute procedures without unilateral custody or arbitrary settlement.

## Current on-chain controls

- Registry owner can register, suspend, reactivate and update profile hashes.
- Registry ownership transfer is two-step.
- Escrow accepts only currently active registered primary and backup arbitrators at proposal, seller acceptance and funding.
- Once funded, later suspension does not disable the selected arbitrators from resolving that existing escrow.
- Seller accepts exact terms and arbitrator addresses before buyer funding.
- Primary submits a provisional decision; backup may submit after seven days if the primary has not acted. Either arbitrator can recuse; both parties must approve the same active replacement pair before adjudication continues.
- One appeal is available to the losing party within three days, with a 2% bond. The other arbitrator decides the appeal; a changed outcome returns the bond, while an unchanged outcome awards it to the other party.
- Unappealed provisional decisions can be finalized by anyone after three days. No automatic deadlock payout exists; funds remain locked if no valid panel can be agreed.
- Only buyer/seller submit evidence hashes; evidence content remains off-chain.
- SafeERC20, ReentrancyGuard, exact inbound token amount and state-before-transfer patterns are used. The escrow now binds to one immutable supported token address at deployment; arbitrary caller-selected tokens are rejected. This is a deployment-level token selection, not a live allowlist.

## Adversarial test coverage added

The separate `test/TOJOEscrowAdversarial.t.sol` suite adds regression scenarios for appeal-bond outcomes, losing-party appeal authorization, appeal expiry, recusal and replacement agreement, rejected old-arbitrator decisions, exact delivery-deadline behavior, fee-on-transfer funding rejection, callback-token reentrancy attempts, terminal-state replay and unauthorized dispute actions. See `docs/ADVERSARIAL_TESTING.md` for the test matrix and remaining review targets.

These are mock-based regression tests. They do not prove safety against arbitrary token contracts or replace independent review.

## Remaining security and launch requirements

- Independent audit and remediation; do not treat passing unit tests as an audit.
- Run the new adversarial suite, broaden stateful invariant handlers to cover disputes, appeals, replacement, refunds and multiple escrows, and add additional malicious-token models. The existing invariant handler currently focuses on dual-confirmation release and principal collateralization.
- Review registry-owner powers, multisig threshold, timelock/change notice and key compromise procedures. The deployment helper now rejects an EOA registry owner and requires a deployed contract owner; this does not prove that the contract is a properly configured Safe multisig.
- Extend and independently review the appeal/replacement mechanism, case portal privacy, evidence retention and dispute service-level monitoring. The current single appeal and mutual-replacement flow is a prototype control, not a complete legal arbitration framework.
- Restrict supported token contracts through a reviewed allowlist.
- Public testnet trial, incident response, monitoring and operational drills.
- Legal/regulatory review for every launch jurisdiction, including arbitration enforceability, consumer rights, sanctions and payment/stablecoin rules.

Do not deploy this prototype to mainnet or invite real deposits.

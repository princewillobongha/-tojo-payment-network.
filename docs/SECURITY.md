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
- Before reviewing evidence, each arbitrator must disclose any case-specific conflict. If a conflict exists, the arbitrator must recuse. The current prototype does not implement on-chain recusal or replacement; production must provide a mutually accepted replacement path.
- No arbitrator should accept gifts, side payments, instructions or contingent compensation from either party. Any permitted fixed fee must be disclosed before acceptance and must not depend on who wins.

## Case procedure and decision standard

1. The contract locks the escrow after the seller accepts the proposed terms and the buyer funds it.
2. A dispute can be opened only under the contract's confirmation and timing rules. Funds remain locked.
3. Both parties receive the same case reference, submission deadline and evidence requirements in the off-chain case portal.
4. Evidence should be relevant, time-stamped where possible, attributable to its source and shared with both parties. Personal data should be minimized and access controlled.
5. Each party must have a fair opportunity to respond. The arbitrator must assess the agreed order terms, transaction records, delivery/receipt evidence and applicable published rules.
6. The arbitrator issues a reasoned decision stating the facts relied on, rule applied, outcome and any disclosed conflict/recusal.
7. The primary arbitrator can decide immediately in the prototype. If the primary has not decided within seven days after the dispute opens, the backup can decide.
8. A decision sends the full escrow amount either to the seller or back to the buyer. The contract prevents a second resolution after the first valid resolution.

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

The current prototype has no appeal mechanism. It also has no automatic timeout settlement if both arbitrators fail to act. This is deliberate: automatically sending disputed funds to either side could be unfair. Before real-money use, TOJO must define and implement a review/appeal route, arbitrator recusal/replacement, deadlock handling and an emergency process that cannot be abused to seize funds. Any appeal design must specify whether funds remain locked during review, who can hear the appeal, whether a bond or fee applies, and how to prevent repeat appeals or griefing.

## Current on-chain controls

- Registry owner can register, suspend, reactivate and update profile hashes.
- Registry ownership transfer is two-step.
- Escrow accepts only currently active registered primary and backup arbitrators at proposal, seller acceptance and funding.
- Once funded, later suspension does not disable the selected arbitrators from resolving that existing escrow.
- Seller accepts exact terms and arbitrator addresses before buyer funding.
- Primary arbitrator can resolve; backup can resolve after seven days if unresolved.
- Only buyer/seller submit evidence hashes; evidence content remains off-chain.
- SafeERC20, ReentrancyGuard, exact inbound token amount and state-before-transfer patterns are used.

## Remaining security and launch requirements

- Independent audit and remediation; do not treat passing unit tests as an audit.
- Fuzz and invariant testing across all escrow state transitions, token edge cases and adversarial call sequences.
- Review registry-owner powers, multisig threshold, timelock/change notice and key compromise procedures.
- Implement appeals, recusal/replacement, case portal privacy, evidence retention and dispute service-level monitoring.
- Restrict supported token contracts through a reviewed allowlist.
- Public testnet trial, incident response, monitoring and operational drills.
- Legal/regulatory review for every launch jurisdiction, including arbitration enforceability, consumer rights, sanctions and payment/stablecoin rules.

Do not deploy this prototype to mainnet or invite real deposits.

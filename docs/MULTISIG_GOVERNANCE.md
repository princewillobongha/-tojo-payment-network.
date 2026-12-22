# TOJO Multisig Governance Standard

## Purpose and current status

The arbitrator registry owner can register, suspend, reactivate and update arbitrator profile commitments. This is a critical administrative trust boundary. A personal EOA must not control production registry administration.

The deployment helper requires the registry owner to have deployed contract code. This is a guardrail, not proof that the address is a Safe or that its signers and threshold are appropriate. No production multisig has been deployed or configured by this repository change.

## Proposed production configuration

- Use a standard, independently verified Safe deployment on the target network.
- Initial recommendation: 3-of-5 signer threshold, subject to operational and jurisdictional review.
- Five distinct human signers; no shared seed phrases, devices or custody arrangements.
- Use hardware-backed signing where possible and independently stored recovery procedures.
- Signers should represent separate functions such as security, operations, compliance, independent governance and treasury/risk. Avoid a single person controlling multiple seats.
- Publish the Safe address, chain, threshold, signer-role descriptions, appointment/removal process and governance contact channel.
- Never publish seed phrases, private keys, recovery shares or sensitive personal identity documents.

## Change-control policy

1. Registry registration, suspension, reactivation and profile changes require an approved multisig transaction.
2. Every proposed change must include a written rationale, conflict check, evidence record and public notice where lawful.
3. For routine changes, use a minimum 48-hour public notice period before execution.
4. For urgent suspected key compromise or credible arbitrator misconduct, allow an emergency suspension process, with a public post-action explanation and independent review.
5. Maintain a transaction log and quarterly review of signer access, device security and recovery readiness.
6. Rotate signers only through documented multisig governance. Test signer replacement and recovery on testnet before production.
7. Keep treasury control separate from registry administration. Registry owners must not be able to transfer escrow principal.

## Deployment checklist

- [ ] Select target chain and verify the Safe deployment address from the official Safe deployment registry.
- [ ] Approve signer identities, independence, geographic distribution and availability.
- [ ] Deploy/configure Safe with agreed threshold; test normal and emergency transactions on testnet.
- [ ] Verify the Safe contract bytecode and address on the block explorer.
- [ ] Deploy registry with Safe as initial owner.
- [ ] Verify owner() equals the intended Safe address.
- [ ] Verify no EOA or deployer retains registry ownership.
- [ ] Publish governance charter, signers' role descriptions and emergency process.
- [ ] Conduct a key-loss, compromised-signer and unavailable-signer drill.

A contract-code check in the deployment script is only a minimum guardrail. Operators must independently verify the multisig implementation and configuration.

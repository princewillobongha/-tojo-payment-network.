// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {ITOJOArbitratorRegistry} from "./interfaces/ITOJOArbitratorRegistry.sol";

/// @title TOJOEscrow
/// @notice Experimental non-custodial ERC-20 escrow with mutually approved arbitration governance.
/// @dev Testnet prototype only. Not audited and not suitable for real funds.
contract TOJOEscrow is ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint64 public constant BACKUP_ARBITRATION_DELAY = 7 days;
    uint64 public constant APPEAL_PERIOD = 3 days;
    uint16 public constant APPEAL_BOND_BPS = 200; // 2% of the escrow amount
    ITOJOArbitratorRegistry public immutable arbitratorRegistry;
    IERC20 public immutable supportedToken;

    enum Status { Proposed, Accepted, Funded, Delivered, Disputed, DecisionPending, Released, Refunded, Cancelled }

    struct Escrow {
        address buyer;
        address seller;
        address arbitrator;
        address backupArbitrator;
        IERC20 token;
        uint256 amount;
        uint64 deliveryDeadline;
        uint64 reviewPeriod;
        uint64 proposalExpiry;
        uint64 deliveredAt;
        uint64 disputedAt;
        bytes32 buyerEvidenceHash;
        bytes32 sellerEvidenceHash;
        bool buyerReceived;
        bool sellerDelivered;
        Status status;
        bool primaryRecused;
        bool backupRecused;
        address decisionBy;
        uint64 decisionAt;
        bool proposedReleaseToSeller;
        bool appealFiled;
        address appealBy;
        uint256 appealBond;
        address replacementPrimary;
        address replacementBackup;
        bool buyerApprovedReplacement;
        bool sellerApprovedReplacement;
    }

    uint256 public nextEscrowId = 1;
    mapping(uint256 => Escrow) private escrows;

    error InvalidAddress();
    error UnsupportedToken();
    error InvalidAmount();
    error InvalidDeadline();
    error InvalidReviewPeriod();
    error EscrowNotFound();
    error Unauthorized();
    error InvalidStatus();
    error DeadlinePassed();
    error ReviewPeriodExpired();
    error ReviewPeriodActive();
    error EmptyEvidence();
    error BackupArbitrationNotReady();
    error ArbitratorNotApproved();
    error ArbitratorNotEligible();
    error AppealNotAvailable();
    error AppealPeriodActive();
    error AppealPeriodExpired();
    error ReplacementMismatch();
    error ReplacementNotReady();
    error AlreadyRecused();

    event EscrowProposed(uint256 indexed escrowId, address indexed buyer, address indexed seller, address arbitrator, address backupArbitrator, address token, uint256 amount, uint64 proposalExpiry);
    event EscrowAccepted(uint256 indexed escrowId, address indexed seller);
    event EscrowCreated(uint256 indexed escrowId, address indexed buyer, address indexed seller, address token, uint256 amount, uint64 deliveryDeadline, uint64 reviewPeriod);
    event EscrowCancelled(uint256 indexed escrowId);
    event DeliveryMarked(uint256 indexed escrowId, uint64 deliveredAt);
    event BuyerReceiptConfirmed(uint256 indexed escrowId);
    event DisputeOpened(uint256 indexed escrowId, address indexed openedBy, uint64 disputedAt);
    event DisputeEvidenceSubmitted(uint256 indexed escrowId, address indexed submittedBy, bytes32 evidenceHash);
    event ArbitratorRecused(uint256 indexed escrowId, address indexed arbitrator);
    event ReplacementApproval(uint256 indexed escrowId, address indexed party, address primary, address backup);
    event ArbitratorsReplaced(uint256 indexed escrowId, address oldPrimary, address oldBackup, address newPrimary, address newBackup);
    event ProvisionalDecision(uint256 indexed escrowId, address indexed arbitrator, bool releaseToSeller, uint64 appealDeadline);
    event AppealFiled(uint256 indexed escrowId, address indexed appellant, uint256 bond);
    event AppealDecision(uint256 indexed escrowId, address indexed arbitrator, bool releaseToSeller, bool changedOutcome);
    event EscrowReleased(uint256 indexed escrowId, address indexed recipient, uint256 amount);
    event EscrowRefunded(uint256 indexed escrowId, address indexed recipient, uint256 amount);
    event DisputeResolved(uint256 indexed escrowId, address indexed resolver, bool releaseToSeller);

    constructor(ITOJOArbitratorRegistry registry_, IERC20 supportedToken_) {
        if (address(registry_) == address(0) || address(supportedToken_) == address(0)) revert InvalidAddress();
        arbitratorRegistry = registry_;
        supportedToken = supportedToken_;
    }

    function proposeEscrow(
        address seller, address arbitrator, address backupArbitrator, IERC20 token,
        uint256 amount, uint64 deliveryDeadline, uint64 reviewPeriod, uint64 proposalExpiry
    ) external returns (uint256 escrowId) {
        if (seller == address(0) || arbitrator == address(0) || backupArbitrator == address(0) || address(token) == address(0)) revert InvalidAddress();
        if (seller == msg.sender || arbitrator == msg.sender || backupArbitrator == msg.sender || arbitrator == seller || backupArbitrator == seller || arbitrator == backupArbitrator) revert InvalidAddress();
        if (address(token) != address(supportedToken)) revert UnsupportedToken();
        if (amount == 0) revert InvalidAmount();
        if (deliveryDeadline <= block.timestamp || proposalExpiry <= block.timestamp || proposalExpiry >= deliveryDeadline) revert InvalidDeadline();
        if (reviewPeriod == 0) revert InvalidReviewPeriod();
        if (!arbitratorRegistry.isActive(arbitrator) || !arbitratorRegistry.isActive(backupArbitrator)) revert ArbitratorNotApproved();

        escrowId = nextEscrowId++;
        Escrow storage e = escrows[escrowId];
        e.buyer = msg.sender;
        e.seller = seller;
        e.arbitrator = arbitrator;
        e.backupArbitrator = backupArbitrator;
        e.token = token;
        e.amount = amount;
        e.deliveryDeadline = deliveryDeadline;
        e.reviewPeriod = reviewPeriod;
        e.proposalExpiry = proposalExpiry;
        e.status = Status.Proposed;
        emit EscrowProposed(escrowId, msg.sender, seller, arbitrator, backupArbitrator, address(token), amount, proposalExpiry);
    }

    function acceptEscrow(uint256 escrowId) external {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.seller) revert Unauthorized();
        if (e.status != Status.Proposed) revert InvalidStatus();
        if (block.timestamp > e.proposalExpiry) revert DeadlinePassed();
        _requireActivePair(e.arbitrator, e.backupArbitrator);
        e.status = Status.Accepted;
        emit EscrowAccepted(escrowId, msg.sender);
    }

    function fundEscrow(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer) revert Unauthorized();
        if (e.status != Status.Accepted) revert InvalidStatus();
        if (block.timestamp > e.proposalExpiry) revert DeadlinePassed();
        _requireActivePair(e.arbitrator, e.backupArbitrator);
        uint256 beforeBalance = e.token.balanceOf(address(this));
        e.token.safeTransferFrom(msg.sender, address(this), e.amount);
        if (e.token.balanceOf(address(this)) - beforeBalance != e.amount) revert InvalidAmount();
        e.status = Status.Funded;
        emit EscrowCreated(escrowId, e.buyer, e.seller, address(e.token), e.amount, e.deliveryDeadline, e.reviewPeriod);
    }

    function cancelProposal(uint256 escrowId) external {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer) revert Unauthorized();
        if (e.status != Status.Proposed && e.status != Status.Accepted) revert InvalidStatus();
        e.status = Status.Cancelled;
        emit EscrowCancelled(escrowId);
    }

    function expireProposal(uint256 escrowId) external {
        Escrow storage e = _getEscrow(escrowId);
        if (e.status != Status.Proposed && e.status != Status.Accepted) revert InvalidStatus();
        if (block.timestamp <= e.proposalExpiry) revert DeadlinePassed();
        e.status = Status.Cancelled;
        emit EscrowCancelled(escrowId);
    }

    function markDelivered(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.seller) revert Unauthorized();
        if (e.status != Status.Funded && e.status != Status.Delivered) revert InvalidStatus();
        if (e.sellerDelivered) revert InvalidStatus();
        if (block.timestamp > e.deliveryDeadline) revert DeadlinePassed();
        e.sellerDelivered = true;
        e.deliveredAt = uint64(block.timestamp);
        e.status = Status.Delivered;
        emit DeliveryMarked(escrowId, e.deliveredAt);
        _releaseIfBothConfirmed(escrowId, e);
    }

    function confirmReceipt(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer) revert Unauthorized();
        if (e.status != Status.Funded && e.status != Status.Delivered) revert InvalidStatus();
        if (e.buyerReceived) revert InvalidStatus();
        e.buyerReceived = true;
        emit BuyerReceiptConfirmed(escrowId);
        _releaseIfBothConfirmed(escrowId, e);
    }

    function openDispute(uint256 escrowId) external {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer && msg.sender != e.seller) revert Unauthorized();
        if (e.status != Status.Funded && e.status != Status.Delivered) revert InvalidStatus();
        if (!e.buyerReceived && !e.sellerDelivered) revert InvalidStatus();
        if (e.sellerDelivered && msg.sender == e.buyer && block.timestamp > uint256(e.deliveredAt) + e.reviewPeriod) revert ReviewPeriodExpired();
        if (msg.sender == e.seller) {
            if (e.sellerDelivered) {
                if (block.timestamp <= uint256(e.deliveredAt) + e.reviewPeriod) revert ReviewPeriodActive();
            } else if (!e.buyerReceived || block.timestamp <= e.deliveryDeadline) revert ReviewPeriodActive();
        }
        e.status = Status.Disputed;
        e.disputedAt = uint64(block.timestamp);
        emit DisputeOpened(escrowId, msg.sender, e.disputedAt);
    }

    function submitEvidence(uint256 escrowId, bytes32 evidenceHash) external {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer && msg.sender != e.seller) revert Unauthorized();
        if (e.status != Status.Disputed && e.status != Status.DecisionPending) revert InvalidStatus();
        if (evidenceHash == bytes32(0)) revert EmptyEvidence();
        if (msg.sender == e.buyer) e.buyerEvidenceHash = evidenceHash;
        else e.sellerEvidenceHash = evidenceHash;
        emit DisputeEvidenceSubmitted(escrowId, msg.sender, evidenceHash);
    }

    function refundAfterDeadline(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer) revert Unauthorized();
        if (e.status != Status.Funded || e.sellerDelivered || e.buyerReceived) revert InvalidStatus();
        if (block.timestamp <= e.deliveryDeadline) revert DeadlinePassed();
        e.status = Status.Refunded;
        e.token.safeTransfer(e.buyer, e.amount);
        emit EscrowRefunded(escrowId, e.buyer, e.amount);
    }

    /// @notice An assigned arbitrator may recuse at any point during an open dispute.
    /// Recusal voids any provisional decision and requires both parties to approve replacements.
    function recuse(uint256 escrowId) external {
        Escrow storage e = _getEscrow(escrowId);
        if ((e.status != Status.Disputed && e.status != Status.DecisionPending) || e.appealFiled) revert InvalidStatus();
        if (msg.sender == e.arbitrator) {
            if (e.primaryRecused) revert AlreadyRecused();
            e.primaryRecused = true;
        } else if (msg.sender == e.backupArbitrator) {
            if (e.backupRecused) revert AlreadyRecused();
            e.backupRecused = true;
        } else revert Unauthorized();
        _clearDecision(e);
        emit ArbitratorRecused(escrowId, msg.sender);
    }

    /// @notice Either party proposes the same replacement pair; the other party must approve it.
    function approveReplacement(uint256 escrowId, address newPrimary, address newBackup) external {
        Escrow storage e = _getEscrow(escrowId);
        if (e.status != Status.Disputed) revert InvalidStatus();
        if (msg.sender != e.buyer && msg.sender != e.seller) revert Unauthorized();
        if (newPrimary == address(0) || newBackup == address(0) || newPrimary == newBackup ||
            newPrimary == e.buyer || newPrimary == e.seller || newBackup == e.buyer || newBackup == e.seller) revert InvalidAddress();
        _requireActivePair(newPrimary, newBackup);

        if (e.replacementPrimary == address(0)) {
            e.replacementPrimary = newPrimary;
            e.replacementBackup = newBackup;
        } else if (e.replacementPrimary != newPrimary || e.replacementBackup != newBackup) {
            revert ReplacementMismatch();
        }

        if (msg.sender == e.buyer) e.buyerApprovedReplacement = true;
        else e.sellerApprovedReplacement = true;
        emit ReplacementApproval(escrowId, msg.sender, newPrimary, newBackup);

        if (e.buyerApprovedReplacement && e.sellerApprovedReplacement) {
            address oldPrimary = e.arbitrator;
            address oldBackup = e.backupArbitrator;
            e.arbitrator = newPrimary;
            e.backupArbitrator = newBackup;
            e.primaryRecused = false;
            e.backupRecused = false;
            e.replacementPrimary = address(0);
            e.replacementBackup = address(0);
            e.buyerApprovedReplacement = false;
            e.sellerApprovedReplacement = false;
            e.disputedAt = uint64(block.timestamp);
            emit ArbitratorsReplaced(escrowId, oldPrimary, oldBackup, newPrimary, newBackup);
        }
    }

    /// @notice First-instance decision. Funds stay locked for the appeal window.
    function submitDecision(uint256 escrowId, bool releaseToSeller) external {
        Escrow storage e = _getEscrow(escrowId);
        if (e.status != Status.Disputed) revert InvalidStatus();
        _requireDecisionAuthority(e, msg.sender);
        e.status = Status.DecisionPending;
        e.decisionBy = msg.sender;
        e.decisionAt = uint64(block.timestamp);
        e.proposedReleaseToSeller = releaseToSeller;
        emit ProvisionalDecision(escrowId, msg.sender, releaseToSeller, uint64(block.timestamp + APPEAL_PERIOD));
    }

    /// @notice Losing party may file one appeal with a 2% bond before the appeal window closes.
    function fileAppeal(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (e.status != Status.DecisionPending || e.appealFiled) revert AppealNotAvailable();
        _otherEligibleArbitrator(e, e.decisionBy);
        if (block.timestamp > uint256(e.decisionAt) + APPEAL_PERIOD) revert AppealPeriodExpired();
        address losingParty = e.proposedReleaseToSeller ? e.buyer : e.seller;
        if (msg.sender != losingParty) revert Unauthorized();
        uint256 bond = (e.amount * APPEAL_BOND_BPS) / 10_000;
        if (bond == 0) bond = 1;
        uint256 beforeBalance = e.token.balanceOf(address(this));
        e.token.safeTransferFrom(msg.sender, address(this), bond);
        if (e.token.balanceOf(address(this)) - beforeBalance != bond) revert InvalidAmount();
        e.appealFiled = true;
        e.appealBy = msg.sender;
        e.appealBond = bond;
        emit AppealFiled(escrowId, msg.sender, bond);
    }

    /// @notice Alternate arbitrator hears the single appeal; their ruling is final.
    function decideAppeal(uint256 escrowId, bool releaseToSeller) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (e.status != Status.DecisionPending || !e.appealFiled) revert AppealNotAvailable();
        address appealArbitrator = _otherEligibleArbitrator(e, e.decisionBy);
        if (msg.sender != appealArbitrator) revert Unauthorized();
        bool changed = releaseToSeller != e.proposedReleaseToSeller;
        address appellant = e.appealBy;
        uint256 bond = e.appealBond;
        e.appealBond = 0;
        _settle(escrowId, e, releaseToSeller, msg.sender);
        if (changed) e.token.safeTransfer(appellant, bond);
        else e.token.safeTransfer(appellant == e.buyer ? e.seller : e.buyer, bond);
        emit AppealDecision(escrowId, msg.sender, releaseToSeller, changed);
    }

    /// @notice Anyone may finalize an unappealed provisional decision after the appeal window.
    function finalizeDecision(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (e.status != Status.DecisionPending || e.appealFiled) revert InvalidStatus();
        if (block.timestamp <= uint256(e.decisionAt) + APPEAL_PERIOD) revert AppealPeriodActive();
        _settle(escrowId, e, e.proposedReleaseToSeller, e.decisionBy);
    }

    function getEscrow(uint256 escrowId) external view returns (Escrow memory) {
        return _getEscrow(escrowId);
    }

    function _requireDecisionAuthority(Escrow storage e, address caller) internal view {
        if (e.primaryRecused || e.backupRecused) revert ArbitratorNotEligible();
        if (caller == e.arbitrator) return;
        if (caller == e.backupArbitrator) {
            if (!e.primaryRecused && block.timestamp < uint256(e.disputedAt) + BACKUP_ARBITRATION_DELAY) revert BackupArbitrationNotReady();
            return;
        }
        revert ArbitratorNotEligible();
    }

    function _otherEligibleArbitrator(Escrow storage e, address firstDecisionMaker) internal view returns (address) {
        if (firstDecisionMaker == e.arbitrator && !e.backupRecused) return e.backupArbitrator;
        if (firstDecisionMaker == e.backupArbitrator && !e.primaryRecused) return e.arbitrator;
        revert ReplacementNotReady();
    }

    function _settle(uint256 escrowId, Escrow storage e, bool releaseToSeller, address resolver) internal {
        if (releaseToSeller) {
            e.status = Status.Released;
            e.token.safeTransfer(e.seller, e.amount);
            emit EscrowReleased(escrowId, e.seller, e.amount);
        } else {
            e.status = Status.Refunded;
            e.token.safeTransfer(e.buyer, e.amount);
            emit EscrowRefunded(escrowId, e.buyer, e.amount);
        }
        emit DisputeResolved(escrowId, resolver, releaseToSeller);
    }

    function _clearDecision(Escrow storage e) internal {
        if (e.status == Status.DecisionPending) {
            e.status = Status.Disputed;
            e.decisionBy = address(0);
            e.decisionAt = 0;
            e.proposedReleaseToSeller = false;
            e.appealFiled = false;
            e.appealBy = address(0);
            e.appealBond = 0;
        }
    }

    function _releaseIfBothConfirmed(uint256 escrowId, Escrow storage e) internal {
        if (e.buyerReceived && e.sellerDelivered) _release(escrowId, e);
    }

    function _release(uint256 escrowId, Escrow storage e) internal {
        e.status = Status.Released;
        e.token.safeTransfer(e.seller, e.amount);
        emit EscrowReleased(escrowId, e.seller, e.amount);
    }

    function _requireActivePair(address primary, address backup) internal view {
        if (!arbitratorRegistry.isActive(primary) || !arbitratorRegistry.isActive(backup)) revert ArbitratorNotApproved();
    }

    function _getEscrow(uint256 escrowId) internal view returns (Escrow storage e) {
        e = escrows[escrowId];
        if (e.buyer == address(0)) revert EscrowNotFound();
    }
}

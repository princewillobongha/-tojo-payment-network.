// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {ITOJOArbitratorRegistry} from "./interfaces/ITOJOArbitratorRegistry.sol";

/// @title TOJOEscrow
/// @notice Experimental non-custodial ERC-20 escrow with seller-approved arbitrators.
/// @dev Prototype only. Not audited and not suitable for real funds.
contract TOJOEscrow is ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint64 public constant BACKUP_ARBITRATION_DELAY = 7 days;
    ITOJOArbitratorRegistry public immutable arbitratorRegistry;

    enum Status { Proposed, Accepted, Funded, Delivered, Disputed, Released, Refunded, Cancelled }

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
    }

    uint256 public nextEscrowId = 1;
    mapping(uint256 => Escrow) private escrows;

    error InvalidAddress();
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

    event EscrowProposed(uint256 indexed escrowId, address indexed buyer, address indexed seller, address arbitrator, address backupArbitrator, address token, uint256 amount, uint64 proposalExpiry);
    event EscrowAccepted(uint256 indexed escrowId, address indexed seller);
    event EscrowCreated(uint256 indexed escrowId, address indexed buyer, address indexed seller, address token, uint256 amount, uint64 deliveryDeadline, uint64 reviewPeriod);
    event EscrowCancelled(uint256 indexed escrowId);
    event DeliveryMarked(uint256 indexed escrowId, uint64 deliveredAt);
    event BuyerReceiptConfirmed(uint256 indexed escrowId);
    event DisputeOpened(uint256 indexed escrowId, address indexed openedBy, uint64 disputedAt);
    event DisputeEvidenceSubmitted(uint256 indexed escrowId, address indexed submittedBy, bytes32 evidenceHash);
    event EscrowReleased(uint256 indexed escrowId, address indexed recipient, uint256 amount);
    event EscrowRefunded(uint256 indexed escrowId, address indexed recipient, uint256 amount);
    event DisputeResolved(uint256 indexed escrowId, address indexed resolver, bool releaseToSeller);

    constructor(ITOJOArbitratorRegistry registry_) {
        if (address(registry_) == address(0)) revert InvalidAddress();
        arbitratorRegistry = registry_;
    }

    /// @notice Buyer proposes exact terms and arbitrators. No funds move at this stage.
    /// @dev Seller must accept these exact terms before the buyer can fund the escrow.
    function proposeEscrow(
        address seller,
        address arbitrator,
        address backupArbitrator,
        IERC20 token,
        uint256 amount,
        uint64 deliveryDeadline,
        uint64 reviewPeriod,
        uint64 proposalExpiry
    ) external returns (uint256 escrowId) {
        if (
            seller == address(0) || arbitrator == address(0) ||
            backupArbitrator == address(0) || address(token) == address(0)
        ) revert InvalidAddress();
        if (
            seller == msg.sender || arbitrator == msg.sender ||
            backupArbitrator == msg.sender || arbitrator == seller ||
            backupArbitrator == seller || arbitrator == backupArbitrator
        ) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();
        if (deliveryDeadline <= block.timestamp || proposalExpiry <= block.timestamp ||
            proposalExpiry >= deliveryDeadline) revert InvalidDeadline();
        if (reviewPeriod == 0) revert InvalidReviewPeriod();
        if (!arbitratorRegistry.isActive(arbitrator) || !arbitratorRegistry.isActive(backupArbitrator)) {
            revert ArbitratorNotApproved();
        }

        escrowId = nextEscrowId++;
        escrows[escrowId] = Escrow({
            buyer: msg.sender,
            seller: seller,
            arbitrator: arbitrator,
            backupArbitrator: backupArbitrator,
            token: token,
            amount: amount,
            deliveryDeadline: deliveryDeadline,
            reviewPeriod: reviewPeriod,
            proposalExpiry: proposalExpiry,
            deliveredAt: 0,
            disputedAt: 0,
            buyerEvidenceHash: bytes32(0),
            sellerEvidenceHash: bytes32(0),
            buyerReceived: false,
            sellerDelivered: false,
            status: Status.Proposed
        });

        emit EscrowProposed(escrowId, msg.sender, seller, arbitrator, backupArbitrator, address(token), amount, proposalExpiry);
    }

    /// @notice Only the named seller can accept the proposed amount, asset, deadlines and both arbitrators.
    function acceptEscrow(uint256 escrowId) external {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.seller) revert Unauthorized();
        if (e.status != Status.Proposed) revert InvalidStatus();
        if (block.timestamp > e.proposalExpiry) revert DeadlinePassed();
        if (!arbitratorRegistry.isActive(e.arbitrator) || !arbitratorRegistry.isActive(e.backupArbitrator)) {
            revert ArbitratorNotApproved();
        }
        e.status = Status.Accepted;
        emit EscrowAccepted(escrowId, msg.sender);
    }

    /// @notice Buyer funds only after seller acceptance. The contract pulls the exact proposed amount.
    function fundEscrow(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer) revert Unauthorized();
        if (e.status != Status.Accepted) revert InvalidStatus();
        if (block.timestamp > e.proposalExpiry) revert DeadlinePassed();
        if (!arbitratorRegistry.isActive(e.arbitrator) || !arbitratorRegistry.isActive(e.backupArbitrator)) {
            revert ArbitratorNotApproved();
        }

        uint256 balanceBefore = e.token.balanceOf(address(this));
        e.token.safeTransferFrom(msg.sender, address(this), e.amount);
        if (e.token.balanceOf(address(this)) - balanceBefore != e.amount) revert InvalidAmount();

        e.status = Status.Funded;
        emit EscrowCreated(escrowId, e.buyer, e.seller, address(e.token), e.amount, e.deliveryDeadline, e.reviewPeriod);
    }

    /// @notice Buyer may cancel before funding; no escrowed funds exist to refund.
    function cancelProposal(uint256 escrowId) external {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer) revert Unauthorized();
        if (e.status != Status.Proposed && e.status != Status.Accepted) revert InvalidStatus();
        e.status = Status.Cancelled;
        emit EscrowCancelled(escrowId);
    }

    /// @notice Anyone may close an un-funded proposal after its acceptance/funding window expires.
    function expireProposal(uint256 escrowId) external {
        Escrow storage e = _getEscrow(escrowId);
        if (e.status != Status.Proposed && e.status != Status.Accepted) revert InvalidStatus();
        if (block.timestamp <= e.proposalExpiry) revert DeadlinePassed();
        e.status = Status.Cancelled;
        emit EscrowCancelled(escrowId);
    }

    /// @notice Seller confirms delivery. This is an assertion, not independent proof.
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

    /// @notice Buyer confirms that the product/service has been received.
    function confirmReceipt(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer) revert Unauthorized();
        if (e.status != Status.Funded && e.status != Status.Delivered) revert InvalidStatus();
        if (e.buyerReceived) revert InvalidStatus();

        e.buyerReceived = true;
        emit BuyerReceiptConfirmed(escrowId);
        _releaseIfBothConfirmed(escrowId, e);
    }

    /// @notice Either party can open a dispute after at least one party has confirmed.
    /// @dev Buyer has the review period after seller delivery; seller can escalate after it expires.
    function openDispute(uint256 escrowId) external {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer && msg.sender != e.seller) revert Unauthorized();
        if (e.status != Status.Funded && e.status != Status.Delivered) revert InvalidStatus();
        if (!e.buyerReceived && !e.sellerDelivered) revert InvalidStatus();
        if (e.sellerDelivered && msg.sender == e.buyer &&
            block.timestamp > uint256(e.deliveredAt) + e.reviewPeriod) {
            revert ReviewPeriodExpired();
        }
        if (msg.sender == e.seller) {
            if (e.sellerDelivered) {
                if (block.timestamp <= uint256(e.deliveredAt) + e.reviewPeriod) {
                    revert ReviewPeriodActive();
                }
            } else if (!e.buyerReceived || block.timestamp <= e.deliveryDeadline) {
                revert ReviewPeriodActive();
            }
        }
        e.status = Status.Disputed;
        e.disputedAt = uint64(block.timestamp);
        emit DisputeOpened(escrowId, msg.sender, e.disputedAt);
    }

    /// @notice Either party can anchor evidence by submitting its content hash while a dispute is open.
    /// @dev Store actual evidence off-chain; never put private personal data directly on-chain.
    function submitEvidence(uint256 escrowId, bytes32 evidenceHash) external {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer && msg.sender != e.seller) revert Unauthorized();
        if (e.status != Status.Disputed) revert InvalidStatus();
        if (evidenceHash == bytes32(0)) revert EmptyEvidence();

        if (msg.sender == e.buyer) {
            e.buyerEvidenceHash = evidenceHash;
        } else {
            e.sellerEvidenceHash = evidenceHash;
        }
        emit DisputeEvidenceSubmitted(escrowId, msg.sender, evidenceHash);
    }

    /// @notice Buyer may reclaim funds if seller missed the deadline and neither party confirmed.
    function refundAfterDeadline(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer) revert Unauthorized();
        if (e.status != Status.Funded || e.sellerDelivered || e.buyerReceived) revert InvalidStatus();
        if (block.timestamp <= e.deliveryDeadline) revert DeadlinePassed();
        e.status = Status.Refunded;
        e.token.safeTransfer(e.buyer, e.amount);
        emit EscrowRefunded(escrowId, e.buyer, e.amount);
    }

    /// @notice Primary arbitrator can resolve immediately; backup can resolve after seven days.
    function resolveDispute(uint256 escrowId, bool releaseToSeller) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (e.status != Status.Disputed) revert InvalidStatus();

        if (msg.sender == e.arbitrator) {
            // Primary arbitrator is authorized immediately.
        } else if (msg.sender == e.backupArbitrator) {
            if (block.timestamp < uint256(e.disputedAt) + BACKUP_ARBITRATION_DELAY) {
                revert BackupArbitrationNotReady();
            }
        } else {
            revert Unauthorized();
        }

        if (releaseToSeller) {
            _release(escrowId, e);
        } else {
            e.status = Status.Refunded;
            e.token.safeTransfer(e.buyer, e.amount);
            emit EscrowRefunded(escrowId, e.buyer, e.amount);
        }
        emit DisputeResolved(escrowId, msg.sender, releaseToSeller);
    }

    function getEscrow(uint256 escrowId) external view returns (Escrow memory) {
        return _getEscrow(escrowId);
    }

    function _releaseIfBothConfirmed(uint256 escrowId, Escrow storage e) internal {
        if (e.buyerReceived && e.sellerDelivered) _release(escrowId, e);
    }

    function _release(uint256 escrowId, Escrow storage e) internal {
        e.status = Status.Released;
        e.token.safeTransfer(e.seller, e.amount);
        emit EscrowReleased(escrowId, e.seller, e.amount);
    }

    function _getEscrow(uint256 escrowId) internal view returns (Escrow storage e) {
        e = escrows[escrowId];
        if (e.buyer == address(0)) revert EscrowNotFound();
    }
}

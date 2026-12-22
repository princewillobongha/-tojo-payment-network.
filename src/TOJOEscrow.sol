// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title TOJOEscrow
/// @notice Experimental non-custodial ERC-20 escrow requiring mutual delivery confirmation.
/// @dev Prototype only. Not audited and not suitable for real funds.
contract TOJOEscrow is ReentrancyGuard {
    using SafeERC20 for IERC20;

    enum Status { Funded, Delivered, Disputed, Released, Refunded }

    struct Escrow {
        address buyer;
        address seller;
        address arbitrator;
        IERC20 token;
        uint256 amount;
        uint64 deliveryDeadline;
        uint64 reviewPeriod;
        uint64 deliveredAt;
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

    event EscrowCreated(uint256 indexed escrowId, address indexed buyer, address indexed seller, address token, uint256 amount, uint64 deliveryDeadline, uint64 reviewPeriod);
    event DeliveryMarked(uint256 indexed escrowId, uint64 deliveredAt);
    event BuyerReceiptConfirmed(uint256 indexed escrowId);
    event DisputeOpened(uint256 indexed escrowId, address indexed openedBy);
    event EscrowReleased(uint256 indexed escrowId, address indexed recipient, uint256 amount);
    event EscrowRefunded(uint256 indexed escrowId, address indexed recipient, uint256 amount);
    event DisputeResolved(uint256 indexed escrowId, bool releaseToSeller);

    /// @notice Buyer creates and funds an escrow after approving the token transfer.
    function createEscrow(address seller, address arbitrator, IERC20 token, uint256 amount, uint64 deliveryDeadline, uint64 reviewPeriod) external nonReentrant returns (uint256 escrowId) {
        if (seller == address(0) || arbitrator == address(0) || address(token) == address(0)) revert InvalidAddress();
        if (seller == msg.sender || arbitrator == msg.sender || arbitrator == seller) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();
        if (deliveryDeadline <= block.timestamp) revert InvalidDeadline();
        if (reviewPeriod == 0) revert InvalidReviewPeriod();

        escrowId = nextEscrowId++;
        escrows[escrowId] = Escrow({
            buyer: msg.sender,
            seller: seller,
            arbitrator: arbitrator,
            token: token,
            amount: amount,
            deliveryDeadline: deliveryDeadline,
            reviewPeriod: reviewPeriod,
            deliveredAt: 0,
            buyerReceived: false,
            sellerDelivered: false,
            status: Status.Funded
        });

        // Reject fee-on-transfer tokens: the contract must receive the exact agreed amount.
        uint256 balanceBefore = token.balanceOf(address(this));
        token.safeTransferFrom(msg.sender, address(this), amount);
        if (token.balanceOf(address(this)) - balanceBefore != amount) revert InvalidAmount();

        emit EscrowCreated(escrowId, msg.sender, seller, address(token), amount, deliveryDeadline, reviewPeriod);
    }

    /// @notice Seller confirms dispatch/delivery. This is an assertion, not independent proof.
    /// @dev Payment is not released unless the buyer has also confirmed receipt.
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
    /// @dev May be called before or after the seller's delivery confirmation.
    function confirmReceipt(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer) revert Unauthorized();
        if (e.status != Status.Funded && e.status != Status.Delivered) revert InvalidStatus();
        if (e.buyerReceived) revert InvalidStatus();

        e.buyerReceived = true;
        emit BuyerReceiptConfirmed(escrowId);

        _releaseIfBothConfirmed(escrowId, e);
    }

    /// @notice Either party may open a dispute after seller delivery is marked.
    /// @dev Buyer must dispute within the review period; seller may escalate after it if buyer is silent.
    function openDispute(uint256 escrowId) external {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer && msg.sender != e.seller) revert Unauthorized();
        if (e.status != Status.Funded && e.status != Status.Delivered) revert InvalidStatus();
        if (!e.buyerReceived && !e.sellerDelivered) revert InvalidStatus();
        if (e.sellerDelivered && msg.sender == e.buyer &&
            block.timestamp > uint256(e.deliveredAt) + e.reviewPeriod) {
            revert ReviewPeriodExpired();
        }
        if (msg.sender == e.seller &&
            (!e.sellerDelivered || block.timestamp <= uint256(e.deliveredAt) + e.reviewPeriod)) {
            revert ReviewPeriodActive();
        }
        e.status = Status.Disputed;
        emit DisputeOpened(escrowId, msg.sender);
    }

    /// @notice Buyer may reclaim funds if seller did not mark delivery by deadline.
    function refundAfterDeadline(uint256 escrowId) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.buyer) revert Unauthorized();
        if (e.status != Status.Funded || e.sellerDelivered || e.buyerReceived) revert InvalidStatus();
        if (block.timestamp <= e.deliveryDeadline) revert DeadlinePassed();
        e.status = Status.Refunded;
        e.token.safeTransfer(e.buyer, e.amount);
        emit EscrowRefunded(escrowId, e.buyer, e.amount);
    }

    /// @notice The named arbitrator resolves a dispute in favor of buyer or seller.
    function resolveDispute(uint256 escrowId, bool releaseToSeller) external nonReentrant {
        Escrow storage e = _getEscrow(escrowId);
        if (msg.sender != e.arbitrator) revert Unauthorized();
        if (e.status != Status.Disputed) revert InvalidStatus();
        if (releaseToSeller) {
            _release(escrowId, e);
        } else {
            e.status = Status.Refunded;
            e.token.safeTransfer(e.buyer, e.amount);
            emit EscrowRefunded(escrowId, e.buyer, e.amount);
        }
        emit DisputeResolved(escrowId, releaseToSeller);
    }

    function getEscrow(uint256 escrowId) external view returns (Escrow memory) { return _getEscrow(escrowId); }

    function _releaseIfBothConfirmed(uint256 escrowId, Escrow storage e) internal {
        if (e.buyerReceived && e.sellerDelivered) {
            _release(escrowId, e);
        }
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

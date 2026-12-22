// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {TOJOEscrow} from "../src/TOJOEscrow.sol";

contract MockUSDC is ERC20 {
    constructor() ERC20("Mock USDC", "mUSDC") {}
    function decimals() public pure override returns (uint8) { return 6; }
    function mint(address to, uint256 amount) external { _mint(to, amount); }
}

contract TOJOEscrowTest is Test {
    TOJOEscrow internal escrow;
    MockUSDC internal token;
    address internal buyer = address(0xB0B);
    address internal seller = address(0x515);
    address internal arbitrator = address(0xA11CE);
    address internal backupArbitrator = address(0xBACC);
    uint256 internal constant AMOUNT = 100e6;

    function setUp() public {
        escrow = new TOJOEscrow();
        token = new MockUSDC();
        token.mint(buyer, AMOUNT * 5);
        vm.prank(buyer);
        token.approve(address(escrow), type(uint256).max);
    }

    function _propose() internal returns (uint256) {
        vm.prank(buyer);
        return escrow.proposeEscrow(
            seller, arbitrator, backupArbitrator, token, AMOUNT,
            uint64(block.timestamp + 7 days), 2 days, uint64(block.timestamp + 1 days)
        );
    }

    function _create() internal returns (uint256 id) {
        id = _propose();
        vm.prank(seller);
        escrow.acceptEscrow(id);
        vm.prank(buyer);
        escrow.fundEscrow(id);
    }

    function testProposalDoesNotLockFundsBeforeSellerAcceptance() public {
        uint256 id = _propose();
        assertEq(token.balanceOf(address(escrow)), 0);
        assertEq(token.balanceOf(buyer), AMOUNT * 5);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Proposed));
    }

    function testOnlyNamedSellerCanAcceptProposal() public {
        uint256 id = _propose();
        vm.prank(address(0xBAD));
        vm.expectRevert(TOJOEscrow.Unauthorized.selector);
        escrow.acceptEscrow(id);
    }

    function testBuyerCannotFundUntilSellerAccepts() public {
        uint256 id = _propose();
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.fundEscrow(id);
    }

    function testSellerAcceptanceAllowsBuyerToFundExactTerms() public {
        uint256 id = _propose();
        vm.prank(seller);
        escrow.acceptEscrow(id);
        vm.prank(buyer);
        escrow.fundEscrow(id);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Funded));
    }

    function testBuyerCanCancelUnfundedProposal() public {
        uint256 id = _propose();
        vm.prank(buyer);
        escrow.cancelProposal(id);
        assertEq(token.balanceOf(address(escrow)), 0);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Cancelled));
    }

    function testSellerCannotAcceptExpiredProposal() public {
        uint256 id = _propose();
        vm.warp(block.timestamp + 1 days + 1);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.DeadlinePassed.selector);
        escrow.acceptEscrow(id);
    }

    function testAnyoneCanExpireUnfundedProposalAfterExpiry() public {
        uint256 id = _propose();
        vm.warp(block.timestamp + 1 days + 1);
        escrow.expireProposal(id);
        assertEq(token.balanceOf(address(escrow)), 0);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Cancelled));
    }

    function testSellerCannotChangeApprovedArbitratorsOrTerms() public {
        uint256 id = _propose();
        vm.prank(seller);
        escrow.acceptEscrow(id);
        TOJOEscrow.Escrow memory e = escrow.getEscrow(id);
        assertEq(e.arbitrator, arbitrator);
        assertEq(e.backupArbitrator, backupArbitrator);
        assertEq(e.amount, AMOUNT);
        vm.prank(buyer);
        escrow.fundEscrow(id);
        assertEq(escrow.getEscrow(id).arbitrator, arbitrator);
        assertEq(escrow.getEscrow(id).backupArbitrator, backupArbitrator);
    }

    function testCreateEscrowLocksExactAmount() public {
        uint256 id = _create();
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertEq(token.balanceOf(buyer), AMOUNT * 4);
        TOJOEscrow.Escrow memory e = escrow.getEscrow(id);
        assertEq(e.buyer, buyer);
        assertEq(e.seller, seller);
        assertEq(e.amount, AMOUNT);
        assertFalse(e.buyerReceived);
        assertFalse(e.sellerDelivered);
        assertEq(uint256(e.status), uint256(TOJOEscrow.Status.Funded));
    }

    function testSellerFirstBuyerConfirmsThenPaymentReleases() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);

        assertEq(token.balanceOf(seller), 0);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertTrue(escrow.getEscrow(id).sellerDelivered);
        assertFalse(escrow.getEscrow(id).buyerReceived);

        vm.prank(buyer);
        escrow.confirmReceipt(id);

        assertEq(token.balanceOf(seller), AMOUNT);
        assertEq(token.balanceOf(address(escrow)), 0);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Released));
    }

    function testBuyerFirstSellerConfirmsThenPaymentReleases() public {
        uint256 id = _create();
        vm.prank(buyer);
        escrow.confirmReceipt(id);

        assertEq(token.balanceOf(seller), 0);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertTrue(escrow.getEscrow(id).buyerReceived);
        assertFalse(escrow.getEscrow(id).sellerDelivered);

        vm.prank(seller);
        escrow.markDelivered(id);

        assertEq(token.balanceOf(seller), AMOUNT);
        assertEq(token.balanceOf(address(escrow)), 0);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Released));
    }

    function testSellerConfirmationAloneNeverReleasesEvenAfterReviewPeriod() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.warp(block.timestamp + 30 days);

        assertEq(token.balanceOf(seller), 0);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Delivered));
    }

    function testBuyerConfirmationAloneDoesNotReleaseAndCanBeDisputed() public {
        uint256 id = _create();
        vm.prank(buyer);
        escrow.confirmReceipt(id);

        assertEq(token.balanceOf(seller), 0);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Funded));

        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.resolveDispute(id, false);

        assertEq(token.balanceOf(buyer), AMOUNT * 5);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Refunded));
    }

    function testBuyerCannotClaimDeadlineRefundAfterConfirmingReceipt() public {
        uint256 id = _create();
        vm.prank(buyer);
        escrow.confirmReceipt(id);
        vm.warp(block.timestamp + 7 days + 1);
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.refundAfterDeadline(id);
    }

    function testBuyerRefundsIfSellerMissesDeliveryDeadline() public {
        uint256 id = _create();
        vm.warp(block.timestamp + 7 days + 1);
        vm.prank(buyer);
        escrow.refundAfterDeadline(id);
        assertEq(token.balanceOf(buyer), AMOUNT * 5);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Refunded));
    }

    function testDisputeCanBeResolvedInBuyersFavor() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.resolveDispute(id, false);
        assertEq(token.balanceOf(buyer), AMOUNT * 5);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Refunded));
    }

    function testSellerCanEscalateIfBuyerDoesNotConfirmWithinReviewPeriod() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.warp(block.timestamp + 2 days + 1);
        vm.prank(seller);
        escrow.openDispute(id);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Disputed));
        assertEq(token.balanceOf(seller), 0);
    }

    function testBuyerCannotOpenDisputeAfterReviewPeriod() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.warp(block.timestamp + 2 days + 1);
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.ReviewPeriodExpired.selector);
        escrow.openDispute(id);
    }

    function testOnlyBuyerCanConfirmReceipt() public {
        uint256 id = _create();
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.Unauthorized.selector);
        escrow.confirmReceipt(id);
    }

    function testOnlyArbitratorsCanResolveDispute() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.Unauthorized.selector);
        escrow.resolveDispute(id, true);
    }

    function testBuyerCanSubmitEvidenceHash() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        bytes32 evidence = keccak256("buyer evidence bundle");
        vm.prank(buyer);
        escrow.submitEvidence(id, evidence);
        assertEq(escrow.getEscrow(id).buyerEvidenceHash, evidence);
    }

    function testSellerCanSubmitEvidenceHash() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        bytes32 evidence = keccak256("seller evidence bundle");
        vm.prank(seller);
        escrow.submitEvidence(id, evidence);
        assertEq(escrow.getEscrow(id).sellerEvidenceHash, evidence);
    }

    function testNonPartyCannotSubmitEvidence() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(address(0xBAD));
        vm.expectRevert(TOJOEscrow.Unauthorized.selector);
        escrow.submitEvidence(id, keccak256("fake"));
    }

    function testCannotSubmitEmptyEvidenceHash() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.EmptyEvidence.selector);
        escrow.submitEvidence(id, bytes32(0));
    }

    function testPrimaryArbitratorCanResolveImmediately() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.resolveDispute(id, false);
        assertEq(token.balanceOf(buyer), AMOUNT * 5);
    }

    function testBackupArbitratorCannotResolveBeforeSevenDays() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(backupArbitrator);
        vm.expectRevert(TOJOEscrow.BackupArbitrationNotReady.selector);
        escrow.resolveDispute(id, false);
    }

    function testBackupArbitratorCanResolveAfterSevenDays() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.warp(block.timestamp + 7 days);
        vm.prank(backupArbitrator);
        escrow.resolveDispute(id, false);
        assertEq(token.balanceOf(buyer), AMOUNT * 5);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Refunded));
    }


    function testSellerCanEscalateAfterDeadlineIfBuyerPreconfirmed() public {
        uint256 id = _create();
        vm.prank(buyer);
        escrow.confirmReceipt(id);
        vm.warp(block.timestamp + 7 days + 1);
        vm.prank(seller);
        escrow.openDispute(id);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Disputed));
        vm.prank(arbitrator);
        escrow.resolveDispute(id, true);
        assertEq(token.balanceOf(seller), AMOUNT);
    }

    function testBackupCannotResolveAfterPrimaryAlreadyResolved() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.resolveDispute(id, false);
        vm.warp(block.timestamp + 7 days);
        vm.prank(backupArbitrator);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.resolveDispute(id, true);
    }

    function testEvidenceCannotBeSubmittedBeforeDispute() public {
        uint256 id = _create();
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.submitEvidence(id, keccak256("evidence"));
    }

    function testCannotMarkDeliveredAfterDeadline() public {
        uint256 id = _create();
        vm.warp(block.timestamp + 7 days + 1);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.DeadlinePassed.selector);
        escrow.markDelivered(id);
    }

    function testCannotConfirmReceiptTwice() public {
        uint256 id = _create();
        vm.prank(buyer);
        escrow.confirmReceipt(id);
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.confirmReceipt(id);
    }
}

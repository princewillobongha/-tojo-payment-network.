// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {TOJOEscrow} from "../src/TOJOEscrow.sol";
import {TOJOArbitratorRegistry} from "../src/TOJOArbitratorRegistry.sol";

contract MockUSDC is ERC20 {
    constructor() ERC20("Mock USDC", "mUSDC") {}
    function decimals() public pure override returns (uint8) { return 6; }
    function mint(address to, uint256 amount) external { _mint(to, amount); }
}

contract TOJOEscrowTest is Test {
    TOJOEscrow internal escrow;
    TOJOArbitratorRegistry internal registry;
    MockUSDC internal token;
    address internal buyer = address(0xB0B);
    address internal seller = address(0x515);
    address internal arbitrator = address(0xA11CE);
    address internal backupArbitrator = address(0xBACC);
    uint256 internal constant AMOUNT = 100e6;

    function setUp() public {
        registry = new TOJOArbitratorRegistry(address(this));
        registry.registerArbitrator(arbitrator, keccak256("primary profile"));
        registry.registerArbitrator(backupArbitrator, keccak256("backup profile"));
        token = new MockUSDC();
        escrow = new TOJOEscrow(registry, token);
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

    function testOnlyConfiguredSupportedTokenCanBeProposed() public {
        MockUSDC otherToken = new MockUSDC();
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.UnsupportedToken.selector);
        escrow.proposeEscrow(
            seller, arbitrator, backupArbitrator, otherToken, AMOUNT,
            uint64(block.timestamp + 7 days), 2 days, uint64(block.timestamp + 1 days)
        );
    }

    function testUnregisteredArbitratorCannotBeProposed() public {
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.ArbitratorNotApproved.selector);
        escrow.proposeEscrow(
            seller, address(0x1234), backupArbitrator, token, AMOUNT,
            uint64(block.timestamp + 7 days), 2 days, uint64(block.timestamp + 1 days)
        );
    }

    function testBothArbitratorsMustBeRegistered() public {
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.ArbitratorNotApproved.selector);
        escrow.proposeEscrow(
            seller, arbitrator, address(0x1234), token, AMOUNT,
            uint64(block.timestamp + 7 days), 2 days, uint64(block.timestamp + 1 days)
        );
    }

    function testSuspendedArbitratorCannotBeUsedForNewProposal() public {
        registry.suspendArbitrator(arbitrator, keccak256("complaint review"));
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.ArbitratorNotApproved.selector);
        escrow.proposeEscrow(
            seller, arbitrator, backupArbitrator, token, AMOUNT,
            uint64(block.timestamp + 7 days), 2 days, uint64(block.timestamp + 1 days)
        );
    }

    function testSuspensionBeforeSellerAcceptanceBlocksFundingFlow() public {
        uint256 id = _propose();
        registry.suspendArbitrator(arbitrator, keccak256("conflict disclosed"));
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.ArbitratorNotApproved.selector);
        escrow.acceptEscrow(id);
    }

    function testSuspensionAfterFundingDoesNotDisableExistingDisputeResolution() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        registry.suspendArbitrator(arbitrator, keccak256("later complaint"));
        vm.prank(arbitrator);
        escrow.submitDecision(id, false);
        vm.warp(block.timestamp + escrow.APPEAL_PERIOD() + 1);
        escrow.finalizeDecision(id);
        assertEq(token.balanceOf(buyer), AMOUNT * 5);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Refunded));
    }

    function testRegistryOwnershipTransferRequiresAcceptance() public {
        address nextOwner = address(0x777);
        registry.transferOwnership(nextOwner);
        vm.prank(address(0x888));
        vm.expectRevert(TOJOArbitratorRegistry.NotPendingOwner.selector);
        registry.acceptOwnership();
        vm.prank(nextOwner);
        registry.acceptOwnership();
        assertEq(registry.owner(), nextOwner);
    }

    function testOnlyRegistryOwnerCanRegisterArbitrators() public {
        vm.prank(address(0x999));
        vm.expectRevert(TOJOArbitratorRegistry.Unauthorized.selector);
        registry.registerArbitrator(address(0x444), keccak256("profile"));
    }

    function testCannotRegisterArbitratorWithEmptyProfileHash() public {
        vm.expectRevert(TOJOArbitratorRegistry.InvalidProfileHash.selector);
        registry.registerArbitrator(address(0x444), bytes32(0));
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
        escrow.submitDecision(id, false);
        vm.warp(block.timestamp + escrow.APPEAL_PERIOD() + 1);
        escrow.finalizeDecision(id);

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
        escrow.submitDecision(id, false);
        vm.warp(block.timestamp + escrow.APPEAL_PERIOD() + 1);
        escrow.finalizeDecision(id);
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

    function testNeitherPartyCanOpenDisputeBeforeAnyConfirmation() public {
        uint256 id = _create();
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.openDispute(id);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.openDispute(id);
    }

    function testSellerCannotEscalateDuringBuyerReviewPeriod() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.ReviewPeriodActive.selector);
        escrow.openDispute(id);
    }

    function testNonPartyCannotOpenDispute() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(address(0xBAD));
        vm.expectRevert(TOJOEscrow.Unauthorized.selector);
        escrow.openDispute(id);
    }

    function testDisputedEscrowCannotUseOrdinaryDeadlineRefund() public {
        uint256 id = _create();
        vm.prank(buyer);
        escrow.confirmReceipt(id);
        vm.warp(block.timestamp + 7 days + 1);
        vm.prank(seller);
        escrow.openDispute(id);
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.refundAfterDeadline(id);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
    }

    function testBackupCanResolveInSellersFavorAfterSevenDays() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.warp(block.timestamp + 7 days);
        vm.prank(backupArbitrator);
        escrow.submitDecision(id, true);
        vm.warp(block.timestamp + escrow.APPEAL_PERIOD() + 1);
        escrow.finalizeDecision(id);
        assertEq(token.balanceOf(seller), AMOUNT);
        assertEq(token.balanceOf(address(escrow)), 0);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Released));
    }

    function testSuspendedArbitratorCannotBeSelectedAfterSuspension() public {
        registry.suspendArbitrator(backupArbitrator, keccak256("performance investigation"));
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.ArbitratorNotApproved.selector);
        escrow.proposeEscrow(
            seller, arbitrator, backupArbitrator, token, AMOUNT,
            uint64(block.timestamp + 7 days), 2 days, uint64(block.timestamp + 1 days)
        );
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
        vm.expectRevert(TOJOEscrow.ArbitratorNotEligible.selector);
        escrow.submitDecision(id, true);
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
        escrow.submitDecision(id, false);
        vm.warp(block.timestamp + escrow.APPEAL_PERIOD() + 1);
        escrow.finalizeDecision(id);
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
        escrow.submitDecision(id, false);
    }

    function testBackupArbitratorCanResolveAfterSevenDays() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.warp(block.timestamp + 7 days);
        vm.prank(backupArbitrator);
        escrow.submitDecision(id, false);
        vm.warp(block.timestamp + escrow.APPEAL_PERIOD() + 1);
        escrow.finalizeDecision(id);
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
        escrow.submitDecision(id, true);
        vm.warp(block.timestamp + escrow.APPEAL_PERIOD() + 1);
        escrow.finalizeDecision(id);
        assertEq(token.balanceOf(seller), AMOUNT);
    }

    function testBackupCannotResolveAfterPrimaryAlreadyResolved() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.submitDecision(id, false);
        vm.warp(block.timestamp + escrow.APPEAL_PERIOD() + 1);
        escrow.finalizeDecision(id);
        vm.warp(block.timestamp + 7 days);
        vm.prank(backupArbitrator);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.submitDecision(id, true);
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

    function testRecusalRequiresMutuallyApprovedReplacementPanel() public {
        address newPrimary = address(0x1111);
        address newBackup = address(0x2222);
        registry.registerArbitrator(newPrimary, keccak256("replacement primary"));
        registry.registerArbitrator(newBackup, keccak256("replacement backup"));
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.recuse(id);
        vm.prank(backupArbitrator);
        vm.expectRevert(TOJOEscrow.ArbitratorNotEligible.selector);
        escrow.submitDecision(id, false);
        vm.prank(buyer);
        escrow.approveReplacement(id, newPrimary, newBackup);
        vm.prank(seller);
        escrow.approveReplacement(id, newPrimary, newBackup);
        vm.prank(newPrimary);
        escrow.submitDecision(id, false);
        vm.warp(block.timestamp + escrow.APPEAL_PERIOD() + 1);
        escrow.finalizeDecision(id);
        assertEq(token.balanceOf(buyer), AMOUNT * 5);
    }

    function testBothPartiesMustApproveReplacementPairAfterRecusal() public {
        address newPrimary = address(0x1111);
        address newBackup = address(0x2222);
        registry.registerArbitrator(newPrimary, keccak256("new primary"));
        registry.registerArbitrator(newBackup, keccak256("new backup"));
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.recuse(id);
        vm.prank(buyer);
        escrow.approveReplacement(id, newPrimary, newBackup);
        assertEq(escrow.getEscrow(id).arbitrator, arbitrator);
        vm.prank(seller);
        escrow.approveReplacement(id, newPrimary, newBackup);
        assertEq(escrow.getEscrow(id).arbitrator, newPrimary);
        assertEq(escrow.getEscrow(id).backupArbitrator, newBackup);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
    }

    function testReplacementPairMustMatchBothPartyApprovals() public {
        address newPrimary = address(0x1111);
        address newBackup = address(0x2222);
        registry.registerArbitrator(newPrimary, keccak256("new primary"));
        registry.registerArbitrator(newBackup, keccak256("new backup"));
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.recuse(id);
        vm.prank(buyer);
        escrow.approveReplacement(id, newPrimary, newBackup);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.ReplacementMismatch.selector);
        escrow.approveReplacement(id, newBackup, newPrimary);
    }

    function testAppealCanReverseProvisionalDecisionAndReturnBond() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.submitDecision(id, false);
        uint256 bond = (AMOUNT * escrow.APPEAL_BOND_BPS()) / 10_000;
        token.mint(seller, bond);
        vm.prank(seller);
        token.approve(address(escrow), bond);
        vm.prank(seller);
        escrow.fileAppeal(id);
        assertEq(token.balanceOf(address(escrow)), AMOUNT + bond);
        vm.prank(backupArbitrator);
        escrow.decideAppeal(id, true);
        assertEq(token.balanceOf(seller), AMOUNT + bond);
        assertEq(token.balanceOf(address(escrow)), 0);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Released));
    }

    function testLosingAppealBondGoesToOtherParty() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.submitDecision(id, false);
        uint256 bond = (AMOUNT * escrow.APPEAL_BOND_BPS()) / 10_000;
        token.mint(seller, bond);
        vm.prank(seller);
        token.approve(address(escrow), bond);
        vm.prank(seller);
        escrow.fileAppeal(id);
        vm.prank(backupArbitrator);
        escrow.decideAppeal(id, false);
        assertEq(token.balanceOf(buyer), AMOUNT * 5 + bond);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Refunded));
    }

    function testUnappealedDecisionCannotFinalizeEarlyAndFundsStayLocked() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.submitDecision(id, true);
        vm.expectRevert(TOJOEscrow.AppealPeriodActive.selector);
        escrow.finalizeDecision(id);
        vm.warp(block.timestamp + 60 days);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.DecisionPending));
    }

    function testBackupCannotSubmitDecisionBeforeSevenDays() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(backupArbitrator);
        vm.expectRevert(TOJOEscrow.BackupArbitrationNotReady.selector);
        escrow.submitDecision(id, false);
    }

    function testCannotRecuseAfterAppealBondIsPosted() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(arbitrator);
        escrow.submitDecision(id, false);
        uint256 bond = (AMOUNT * escrow.APPEAL_BOND_BPS()) / 10_000;
        token.mint(seller, bond);
        vm.prank(seller);
        token.approve(address(escrow), bond);
        vm.prank(seller);
        escrow.fileAppeal(id);
        vm.prank(backupArbitrator);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.recuse(id);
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

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {TOJOEscrow} from "../src/TOJOEscrow.sol";
import {TOJOArbitratorRegistry} from "../src/TOJOArbitratorRegistry.sol";

contract AdversarialMockToken is ERC20 {
    constructor() ERC20("Adversarial USD", "aUSD") {}
    function decimals() public pure override returns (uint8) { return 6; }
    function mint(address to, uint256 amount) external { _mint(to, amount); }
}

contract FeeOnTransferMockToken is AdversarialMockToken {
    function _update(address from, address to, uint256 value) internal override {
        if (from != address(0) && to != address(0)) {
            uint256 fee = value / 100;
            super._update(from, to, value - fee);
            if (fee != 0) super._update(from, address(0), fee);
        } else {
            super._update(from, to, value);
        }
    }
}

contract CallbackMockToken is AdversarialMockToken {
    address public callbackTarget;
    uint256 public callbackEscrowId;
    bool public callbackAttempted;
    bool public callbackSucceeded;

    function configureCallback(address target, uint256 escrowId) external {
        callbackTarget = target;
        callbackEscrowId = escrowId;
        callbackAttempted = false;
        callbackSucceeded = false;
    }

    function transferFrom(address from, address to, uint256 value) public override returns (bool) {
        bool transferred = super.transferFrom(from, to, value);
        if (callbackTarget != address(0)) {
            callbackAttempted = true;
            (callbackSucceeded,) = callbackTarget.call(
                abi.encodeWithSignature("confirmReceipt(uint256)", callbackEscrowId)
            );
        }
        return transferred;
    }
}

contract TOJOEscrowAdversarialTest is Test {
    uint256 internal constant AMOUNT = 100e6;
    uint256 internal constant BUYER_START = 10 * AMOUNT;

    address internal buyer = address(0xB001);
    address internal seller = address(0xB002);
    address internal primary = address(0xA001);
    address internal backup = address(0xA002);
    address internal replacementPrimary = address(0xA003);
    address internal replacementBackup = address(0xA004);

    TOJOArbitratorRegistry internal registry;
    AdversarialMockToken internal token;
    TOJOEscrow internal escrow;

    function setUp() public {
        registry = new TOJOArbitratorRegistry(address(this));
        registry.registerArbitrator(primary, keccak256("primary"));
        registry.registerArbitrator(backup, keccak256("backup"));
        registry.registerArbitrator(replacementPrimary, keccak256("replacement-primary"));
        registry.registerArbitrator(replacementBackup, keccak256("replacement-backup"));

        token = new AdversarialMockToken();
        escrow = new TOJOEscrow(registry, token);
        token.mint(buyer, BUYER_START);
        token.mint(seller, BUYER_START);
        vm.prank(buyer);
        token.approve(address(escrow), type(uint256).max);
        vm.prank(seller);
        token.approve(address(escrow), type(uint256).max);
    }

    function _fund() internal returns (uint256 id) {
        vm.prank(buyer);
        id = escrow.proposeEscrow(
            seller, primary, backup, token, AMOUNT,
            uint64(block.timestamp + 7 days), 2 days, uint64(block.timestamp + 1 days)
        );
        vm.prank(seller);
        escrow.acceptEscrow(id);
        vm.prank(buyer);
        escrow.fundEscrow(id);
    }

    function _openDispute() internal returns (uint256 id) {
        id = _fund();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
    }

    function testAppealChangingOutcomeReturnsBondAndRefundsBuyer() public {
        uint256 id = _openDispute();
        uint256 buyerBeforeAppeal = token.balanceOf(buyer);

        vm.prank(primary);
        escrow.submitDecision(id, true);
        vm.prank(buyer);
        escrow.fileAppeal(id);

        assertEq(escrow.getEscrow(id).appealBond, (AMOUNT * 200) / 10_000);
        vm.prank(backup);
        escrow.decideAppeal(id, false);

        // The buyer paid the bond after this snapshot; returning it restores the
        // pre-appeal balance, so it must not be added a second time here.
        assertEq(token.balanceOf(buyer), buyerBeforeAppeal + AMOUNT);
        assertEq(token.balanceOf(seller), BUYER_START);
        assertEq(token.balanceOf(address(escrow)), 0);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Refunded));
    }

    function testAppealKeepingOutcomeAwardsBondToOtherParty() public {
        uint256 id = _openDispute();
        uint256 buyerBeforeAppeal = token.balanceOf(buyer);

        vm.prank(primary);
        escrow.submitDecision(id, false);
        vm.prank(seller);
        escrow.fileAppeal(id);

        vm.prank(backup);
        escrow.decideAppeal(id, false);

        assertEq(token.balanceOf(buyer), buyerBeforeAppeal + AMOUNT + (AMOUNT * 200) / 10_000);
        assertEq(token.balanceOf(address(escrow)), 0);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Refunded));
    }

    function testWinningPartyCannotFileAppeal() public {
        uint256 id = _openDispute();
        vm.prank(primary);
        escrow.submitDecision(id, true);

        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.Unauthorized.selector);
        escrow.fileAppeal(id);
    }

    function testAppealCannotBeFiledAfterWindow() public {
        uint256 id = _openDispute();
        vm.prank(primary);
        escrow.submitDecision(id, true);
        vm.warp(block.timestamp + escrow.APPEAL_PERIOD() + 1);
        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.AppealPeriodExpired.selector);
        escrow.fileAppeal(id);
    }

    function testRecusalVoidsProvisionalDecisionAndRequiresMutualReplacement() public {
        uint256 id = _openDispute();
        vm.prank(primary);
        escrow.submitDecision(id, true);
        vm.prank(primary);
        escrow.recuse(id);

        TOJOEscrow.Escrow memory afterRecusal = escrow.getEscrow(id);
        assertEq(uint256(afterRecusal.status), uint256(TOJOEscrow.Status.Disputed));
        assertEq(afterRecusal.decisionBy, address(0));
        assertEq(afterRecusal.decisionAt, 0);
        assertTrue(afterRecusal.primaryRecused);

        vm.prank(buyer);
        escrow.approveReplacement(id, replacementPrimary, replacementBackup);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.ReplacementMismatch.selector);
        escrow.approveReplacement(id, replacementBackup, replacementPrimary);

        vm.prank(seller);
        escrow.approveReplacement(id, replacementPrimary, replacementBackup);

        TOJOEscrow.Escrow memory replaced = escrow.getEscrow(id);
        assertEq(replaced.arbitrator, replacementPrimary);
        assertEq(replaced.backupArbitrator, replacementBackup);
        assertFalse(replaced.primaryRecused);
        assertFalse(replaced.backupRecused);
        assertFalse(replaced.buyerApprovedReplacement);
        assertFalse(replaced.sellerApprovedReplacement);
    }

    function testBackupCannotDecideWhilePrimaryRecusalRequiresReplacement() public {
        uint256 id = _openDispute();
        vm.prank(primary);
        escrow.recuse(id);

        vm.prank(backup);
        vm.expectRevert(TOJOEscrow.ArbitratorNotEligible.selector);
        escrow.submitDecision(id, false);
    }

    function testOldArbitratorCannotDecideAfterReplacement() public {
        uint256 id = _openDispute();
        vm.prank(primary);
        escrow.recuse(id);
        vm.prank(buyer);
        escrow.approveReplacement(id, replacementPrimary, replacementBackup);
        vm.prank(seller);
        escrow.approveReplacement(id, replacementPrimary, replacementBackup);

        vm.prank(primary);
        vm.expectRevert(TOJOEscrow.ArbitratorNotEligible.selector);
        escrow.submitDecision(id, false);
    }

    function testDeliveryIsAllowedAtExactDeadlineButNotAfter() public {
        uint256 id = _fund();
        uint64 deadline = escrow.getEscrow(id).deliveryDeadline;
        vm.warp(deadline);
        vm.prank(seller);
        escrow.markDelivered(id);
        assertTrue(escrow.getEscrow(id).sellerDelivered);

        uint256 secondId = _fund();
        uint64 secondDeadline = escrow.getEscrow(secondId).deliveryDeadline;
        vm.warp(uint256(secondDeadline) + 1);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.DeadlinePassed.selector);
        escrow.markDelivered(secondId);
    }

    function testFeeOnTransferTokenIsRejectedAndProposalRemainsAccepted() public {
        FeeOnTransferMockToken feeToken = new FeeOnTransferMockToken();
        TOJOEscrow feeEscrow = new TOJOEscrow(registry, feeToken);
        feeToken.mint(buyer, AMOUNT);
        vm.prank(buyer);
        feeToken.approve(address(feeEscrow), AMOUNT);

        vm.prank(buyer);
        uint256 id = feeEscrow.proposeEscrow(
            seller, primary, backup, feeToken, AMOUNT,
            uint64(block.timestamp + 7 days), 2 days, uint64(block.timestamp + 1 days)
        );
        vm.prank(seller);
        feeEscrow.acceptEscrow(id);

        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.InvalidAmount.selector);
        feeEscrow.fundEscrow(id);

        assertEq(feeToken.balanceOf(address(feeEscrow)), 0);
        assertEq(uint256(feeEscrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Accepted));
    }

    function testReentrantTokenCallbackCannotConfirmDuringFunding() public {
        CallbackMockToken callbackToken = new CallbackMockToken();
        TOJOEscrow callbackEscrow = new TOJOEscrow(registry, callbackToken);
        callbackToken.mint(buyer, AMOUNT);
        vm.prank(buyer);
        callbackToken.approve(address(callbackEscrow), AMOUNT);

        vm.prank(buyer);
        uint256 id = callbackEscrow.proposeEscrow(
            seller, primary, backup, callbackToken, AMOUNT,
            uint64(block.timestamp + 7 days), 2 days, uint64(block.timestamp + 1 days)
        );
        vm.prank(seller);
        callbackEscrow.acceptEscrow(id);
        callbackToken.configureCallback(address(callbackEscrow), id);

        vm.prank(buyer);
        callbackEscrow.fundEscrow(id);

        assertTrue(callbackToken.callbackAttempted());
        assertFalse(callbackToken.callbackSucceeded());
        assertFalse(callbackEscrow.getEscrow(id).buyerReceived);
        assertEq(uint256(callbackEscrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Funded));
        assertEq(callbackToken.balanceOf(address(callbackEscrow)), AMOUNT);
    }

    function testTerminalEscrowCannotBeReleasedTwice() public {
        uint256 id = _fund();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.confirmReceipt(id);

        vm.prank(buyer);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.confirmReceipt(id);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.InvalidStatus.selector);
        escrow.markDelivered(id);
        assertEq(token.balanceOf(seller), BUYER_START + AMOUNT);
        assertEq(token.balanceOf(address(escrow)), 0);
    }

    function testNonPartyCannotFinalizeDisputeOrStealFunds() public {
        uint256 id = _openDispute();
        vm.prank(address(0xBAD));
        vm.expectRevert(TOJOEscrow.ArbitratorNotEligible.selector);
        escrow.submitDecision(id, true);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertEq(token.balanceOf(seller), BUYER_START);
    }
}

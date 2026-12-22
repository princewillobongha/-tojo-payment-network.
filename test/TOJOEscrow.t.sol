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
    uint256 internal constant AMOUNT = 100e6;

    function setUp() public {
        escrow = new TOJOEscrow();
        token = new MockUSDC();
        token.mint(buyer, AMOUNT * 5);
        vm.prank(buyer);
        token.approve(address(escrow), type(uint256).max);
    }

    function _create() internal returns (uint256) {
        vm.prank(buyer);
        return escrow.createEscrow(
            seller, arbitrator, token, AMOUNT, uint64(block.timestamp + 7 days), 2 days
        );
    }

    function testCreateEscrowLocksExactAmount() public {
        uint256 id = _create();
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertEq(token.balanceOf(buyer), AMOUNT * 4);
        TOJOEscrow.Escrow memory e = escrow.getEscrow(id);
        assertEq(e.buyer, buyer);
        assertEq(e.seller, seller);
        assertEq(e.amount, AMOUNT);
        assertEq(uint256(e.status), uint256(TOJOEscrow.Status.Funded));
    }

    function testBuyerConfirmsAndSellerReceivesFunds() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.confirmReceipt(id);
        assertEq(token.balanceOf(seller), AMOUNT);
        assertEq(uint256(escrow.getEscrow(id).status), uint256(TOJOEscrow.Status.Released));
    }

    function testReleaseAfterReviewWindow() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.warp(block.timestamp + 2 days + 1);
        escrow.releaseAfterReview(id);
        assertEq(token.balanceOf(seller), AMOUNT);
    }

    function testBuyerRefundsIfDeliveryDeadlineMissed() public {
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

    function testOnlyBuyerCanConfirmReceipt() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.Unauthorized.selector);
        escrow.confirmReceipt(id);
    }

    function testOnlyArbitratorCanResolveDispute() public {
        uint256 id = _create();
        vm.prank(seller);
        escrow.markDelivered(id);
        vm.prank(buyer);
        escrow.openDispute(id);
        vm.prank(seller);
        vm.expectRevert(TOJOEscrow.Unauthorized.selector);
        escrow.resolveDispute(id, true);
    }
}

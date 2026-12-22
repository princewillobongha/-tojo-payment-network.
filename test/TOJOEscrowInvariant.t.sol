// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {TOJOEscrow} from "../src/TOJOEscrow.sol";
import {TOJOArbitratorRegistry} from "../src/TOJOArbitratorRegistry.sol";

contract InvariantMockUSDC is ERC20 {
    constructor() ERC20("Invariant USDC", "iUSDC") {}
    function decimals() public pure override returns (uint8) { return 6; }
    function mint(address to, uint256 amount) external { _mint(to, amount); }
}

/// @dev Handler only performs valid buyer/seller confirmations in arbitrary order.
contract TOJOEscrowHandler is Test {
    TOJOEscrow public immutable escrow;
    InvariantMockUSDC public immutable token;
    address public immutable buyer;
    address public immutable seller;
    uint256 public immutable escrowId;

    constructor(TOJOEscrow escrow_, InvariantMockUSDC token_, address buyer_, address seller_, uint256 id_) {
        escrow = escrow_;
        token = token_;
        buyer = buyer_;
        seller = seller_;
        escrowId = id_;
    }

    function buyerConfirms() external {
        TOJOEscrow.Escrow memory e = escrow.getEscrow(escrowId);
        if ((e.status == TOJOEscrow.Status.Funded || e.status == TOJOEscrow.Status.Delivered) && !e.buyerReceived) {
            vm.prank(buyer);
            try escrow.confirmReceipt(escrowId) {} catch {}
        }
    }

    function sellerMarksDelivered() external {
        TOJOEscrow.Escrow memory e = escrow.getEscrow(escrowId);
        if ((e.status == TOJOEscrow.Status.Funded || e.status == TOJOEscrow.Status.Delivered) &&
            !e.sellerDelivered && block.timestamp <= e.deliveryDeadline) {
            vm.prank(seller);
            try escrow.markDelivered(escrowId) {} catch {}
        }
    }
}

contract TOJOEscrowInvariantTest is StdInvariant, Test {
    uint256 internal constant PRINCIPAL = 100e6;
    TOJOEscrow internal escrow;
    InvariantMockUSDC internal token;
    TOJOEscrowHandler internal handler;
    address internal buyer = address(0xB001);
    address internal seller = address(0xB002);

    function setUp() public {
        TOJOArbitratorRegistry registry = new TOJOArbitratorRegistry(address(this));
        address primary = address(0xA001);
        address backup = address(0xA002);
        registry.registerArbitrator(primary, keccak256("primary"));
        registry.registerArbitrator(backup, keccak256("backup"));

        token = new InvariantMockUSDC();
        escrow = new TOJOEscrow(registry, token);
        token.mint(buyer, PRINCIPAL);
        vm.prank(buyer);
        token.approve(address(escrow), PRINCIPAL);

        vm.prank(buyer);
        uint256 id = escrow.proposeEscrow(
            seller, primary, backup, token, PRINCIPAL,
            uint64(block.timestamp + 30 days), 2 days, uint64(block.timestamp + 1 days)
        );
        vm.prank(seller);
        escrow.acceptEscrow(id);
        vm.prank(buyer);
        escrow.fundEscrow(id);

        handler = new TOJOEscrowHandler(escrow, token, buyer, seller, id);
        targetContract(address(handler));
    }

    /// @dev Principal must remain fully collateralized until both parties confirm,
    /// then exactly the principal is transferred once and the escrow retains zero.
    function invariant_PrincipalIsNeverPartiallyReleased() public view {
        TOJOEscrow.Escrow memory e = escrow.getEscrow(1);
        uint256 held = token.balanceOf(address(escrow));
        if (e.status == TOJOEscrow.Status.Released) {
            assertEq(held, 0);
            assertEq(token.balanceOf(seller), PRINCIPAL);
        } else {
            assertEq(held, PRINCIPAL);
            assertEq(token.balanceOf(seller), 0);
        }
    }

    function invariant_ReleaseRequiresBothIndependentConfirmations() public view {
        TOJOEscrow.Escrow memory e = escrow.getEscrow(1);
        if (e.status == TOJOEscrow.Status.Released) {
            assertTrue(e.buyerReceived);
            assertTrue(e.sellerDelivered);
        }
    }
}

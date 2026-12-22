// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ITOJOArbitratorRegistry} from "./interfaces/ITOJOArbitratorRegistry.sol";

/// @title TOJOArbitratorRegistry
/// @notice Curated registry of arbitrators eligible for NEW TOJO escrow proposals.
/// @dev The owner should be a disclosed, independently controlled multisig. Prototype only.
contract TOJOArbitratorRegistry is ITOJOArbitratorRegistry {
    struct ArbitratorProfile {
        bool active;
        bytes32 profileHash;
    }

    address public owner;
    address public pendingOwner;
    mapping(address => ArbitratorProfile) private profiles;

    error Unauthorized();
    error InvalidAddress();
    error InvalidProfileHash();
    error AlreadyActive();
    error NotActive();
    error NotPendingOwner();

    event OwnershipTransferStarted(address indexed currentOwner, address indexed pendingOwner);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event ArbitratorRegistered(address indexed arbitrator, bytes32 indexed profileHash);
    event ArbitratorSuspended(address indexed arbitrator, bytes32 indexed reasonHash);
    event ArbitratorReactivated(address indexed arbitrator, bytes32 indexed profileHash);
    event ArbitratorProfileUpdated(address indexed arbitrator, bytes32 indexed profileHash);

    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }

    constructor(address initialOwner) {
        if (initialOwner == address(0)) revert InvalidAddress();
        owner = initialOwner;
        emit OwnershipTransferred(address(0), initialOwner);
    }

    /// @notice Start a two-step ownership transfer, ideally to a multisig.
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert InvalidAddress();
        pendingOwner = newOwner;
        emit OwnershipTransferStarted(owner, newOwner);
    }

    function acceptOwnership() external {
        if (msg.sender != pendingOwner) revert NotPendingOwner();
        address oldOwner = owner;
        owner = msg.sender;
        pendingOwner = address(0);
        emit OwnershipTransferred(oldOwner, msg.sender);
    }

    /// @notice Register an arbitrator after off-chain identity, qualification and conflict checks.
    /// @dev profileHash commits to a public/off-chain profile; it does not prove its claims.
    function registerArbitrator(address arbitrator, bytes32 profileHash) external onlyOwner {
        if (arbitrator == address(0)) revert InvalidAddress();
        if (profileHash == bytes32(0)) revert InvalidProfileHash();
        if (profiles[arbitrator].active) revert AlreadyActive();
        profiles[arbitrator] = ArbitratorProfile({active: true, profileHash: profileHash});
        emit ArbitratorRegistered(arbitrator, profileHash);
    }

    /// @notice Suspend an arbitrator from NEW proposals. Existing funded escrows remain resolvable.
    function suspendArbitrator(address arbitrator, bytes32 reasonHash) external onlyOwner {
        if (!profiles[arbitrator].active) revert NotActive();
        profiles[arbitrator].active = false;
        emit ArbitratorSuspended(arbitrator, reasonHash);
    }

    function reactivateArbitrator(address arbitrator, bytes32 profileHash) external onlyOwner {
        if (arbitrator == address(0)) revert InvalidAddress();
        if (profileHash == bytes32(0)) revert InvalidProfileHash();
        if (profiles[arbitrator].active) revert AlreadyActive();
        profiles[arbitrator] = ArbitratorProfile({active: true, profileHash: profileHash});
        emit ArbitratorReactivated(arbitrator, profileHash);
    }

    function updateProfileHash(address arbitrator, bytes32 profileHash) external onlyOwner {
        if (profileHash == bytes32(0)) revert InvalidProfileHash();
        if (!profiles[arbitrator].active) revert NotActive();
        profiles[arbitrator].profileHash = profileHash;
        emit ArbitratorProfileUpdated(arbitrator, profileHash);
    }

    function isActive(address arbitrator) external view override returns (bool) {
        return profiles[arbitrator].active;
    }

    function getProfile(address arbitrator) external view returns (ArbitratorProfile memory) {
        return profiles[arbitrator];
    }
}

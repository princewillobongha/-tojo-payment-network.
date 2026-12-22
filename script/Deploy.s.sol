// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {TOJOEscrow} from "../src/TOJOEscrow.sol";
import {TOJOArbitratorRegistry} from "../src/TOJOArbitratorRegistry.sol";

/// @notice Testnet-only deployment helper. Never use a wallet holding real funds.
contract Deploy is Script {
    function run() external returns (TOJOEscrow deployed) {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address registryOwner = vm.envAddress("ARBITRATOR_REGISTRY_OWNER");
        vm.startBroadcast(deployerKey);
        TOJOArbitratorRegistry registry = new TOJOArbitratorRegistry(registryOwner);
        deployed = new TOJOEscrow(registry);
        vm.stopBroadcast();
    }
}

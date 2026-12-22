// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {TOJOEscrow} from "../src/TOJOEscrow.sol";
import {TOJOArbitratorRegistry} from "../src/TOJOArbitratorRegistry.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @notice Testnet-only deployment helper. Never use a wallet holding real funds.
contract Deploy is Script {
    function run() external returns (TOJOEscrow deployed) {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address registryOwner = vm.envAddress("ARBITRATOR_REGISTRY_OWNER");
        address supportedToken = vm.envAddress("SUPPORTED_TOKEN");
        require(registryOwner.code.length > 0, "Registry owner must be a contract multisig");
        require(supportedToken.code.length > 0, "Supported token must be a deployed contract");
        vm.startBroadcast(deployerKey);
        TOJOArbitratorRegistry registry = new TOJOArbitratorRegistry(registryOwner);
        deployed = new TOJOEscrow(registry, IERC20(supportedToken));
        vm.stopBroadcast();
    }
}

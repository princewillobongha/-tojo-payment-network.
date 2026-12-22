// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {TOJOEscrow} from "../src/TOJOEscrow.sol";

/// @notice Testnet-only deployment helper. Never use a wallet holding real funds.
contract Deploy is Script {
    function run() external returns (TOJOEscrow deployed) {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerKey);
        deployed = new TOJOEscrow();
        vm.stopBroadcast();
    }
}

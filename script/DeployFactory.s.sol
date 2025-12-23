// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {Script, console2} from "forge-std/Script.sol";
import {Factory} from "../src/Factory.sol";

/**
 * @title DeployFactory
 * @notice Deployment script for Uniswap V2 factory contract
 * @dev Run with: forge script script/DeployFactory.s.sol:DeployFactory --rpc-url <network> --broadcast
 */
contract DeployFactory is Script {
    function run() external returns (Factory factory) {
        // Get fee setter from environment variable or use deployer address
        address feeToSetter = vm.envOr("FEE_TO_SETTER", msg.sender);

        vm.startBroadcast();

        // Deploy Factory
        factory = new Factory(feeToSetter);

        vm.stopBroadcast();

        // Log deployment information
        console2.log("====================================");
        console2.log("Factory Deployed");
        console2.log("====================================");
        console2.log("Factory Address:", address(factory));
        console2.log("Fee To Setter:", feeToSetter);
        console2.log(
            "Init Code Hash:",
            vm.toString(factory.INIT_CODE_PAIR_HASH())
        );
        console2.log("Chain ID:", block.chainid);
        console2.log("====================================");

        return factory;
    }
}

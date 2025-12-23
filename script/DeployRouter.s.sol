// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {Script, console2} from "forge-std/Script.sol";
import {Router} from "../src/Router.sol";

/**
 * @title DeployRouter
 * @notice Deployment script for Uniswap V2 router contract
 * @dev Requires Factory and WETH addresses as environment variables or parameters
 * @dev Run with: forge script script/DeployRouter.s.sol:DeployRouter --rpc-url <network> --broadcast
 */
contract DeployRouter is Script {
    function run() external returns (Router router) {
        // Get Factory and WETH addresses from environment variables
        address factory = vm.envAddress("FACTORY_ADDRESS");
        address weth = vm.envAddress("WETH_ADDRESS");

        return run(factory, weth);
    }

    function run(address factory, address weth) public returns (Router router) {
        require(factory != address(0), "Factory address required");
        require(weth != address(0), "WETH address required");

        vm.startBroadcast();

        // Deploy Router
        router = new Router(factory, weth);

        vm.stopBroadcast();

        // Log deployment information
        console2.log("====================================");
        console2.log("Router Deployed");
        console2.log("====================================");
        console2.log("Router Address:", address(router));
        console2.log("Factory Address:", factory);
        console2.log("WETH Address:", weth);
        console2.log("Chain ID:", block.chainid);
        console2.log("====================================");

        return router;
    }
}

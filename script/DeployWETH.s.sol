// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {Script, console2} from "forge-std/Script.sol";
import {WETH} from "../src/WETH.sol";

/**
 * @title DeployWETH
 * @notice Deployment script for wrapped Ether contract
 * @dev Run with: forge script script/DeployWETH.s.sol:DeployWETH --rpc-url <network> --broadcast
 */
contract DeployWETH is Script {
    function run() external returns (WETH weth) {
        vm.startBroadcast();

        // Deploy WETH
        weth = new WETH();

        vm.stopBroadcast();

        // Log deployment information
        console2.log("====================================");
        console2.log("WETH Deployed");
        console2.log("====================================");
        console2.log("WETH Address:", address(weth));
        console2.log("Chain ID:", block.chainid);
        console2.log("====================================");

        return weth;
    }
}

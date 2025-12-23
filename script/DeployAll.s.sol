// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {Script, console2} from "forge-std/Script.sol";
import {Factory} from "../src/Factory.sol";
import {Router} from "../src/Router.sol";
import {WETH} from "../src/WETH.sol";

/**
 * @title DeployAll
 * @notice Comprehensive deployment script for complete Uniswap V2 protocol
 * @dev Deploys WETH, Factory, and Router in sequence
 * @dev Saves deployment addresses to JSON file in deployments/ directory
 *
 * @custom:usage forge script script/DeployAll.s.sol:DeployAll --rpc-url <network> --broadcast
 * @custom:env FEE_TO_SETTER - Address authorized to set protocol fee recipient (optional, defaults to deployer)
 * @custom:env USE_EXISTING_WETH - Set to address to use existing WETH instead of deploying new one
 */
contract DeployAll is Script {
    struct Deployment {
        address weth;
        address factory;
        address router;
        bytes32 initCodeHash;
        address feeToSetter;
        uint256 chainId;
        uint256 timestamp;
    }

    function run() external returns (Deployment memory deployment) {
        // Configuration
        address feeToSetter = vm.envOr("FEE_TO_SETTER", msg.sender);
        address existingWETH = vm.envOr("USE_EXISTING_WETH", address(0));

        console2.log("====================================");
        console2.log("Uniswap V2 Deployment");
        console2.log("====================================");
        console2.log("Deployer:", msg.sender);
        console2.log("Chain ID:", block.chainid);
        console2.log("Fee To Setter:", feeToSetter);

        vm.startBroadcast();

        // Step 1: Deploy or use existing WETH
        WETH weth;
        if (existingWETH != address(0)) {
            console2.log("\nUsing existing WETH at:", existingWETH);
            weth = WETH(payable(existingWETH));
        } else {
            console2.log("\nDeploying WETH...");
            weth = new WETH();
            console2.log("WETH deployed at:", address(weth));
        }

        // Step 2: Deploy Factory
        console2.log("\nDeploying Factory...");
        Factory factory = new Factory(feeToSetter);
        console2.log("Factory deployed at:", address(factory));

        // Step 3: Deploy Router
        console2.log("\nDeploying Router...");
        Router router = new Router(address(factory), address(weth));
        console2.log("Router deployed at:", address(router));

        vm.stopBroadcast();

        // Collect deployment info
        deployment = Deployment({
            weth: address(weth),
            factory: address(factory),
            router: address(router),
            initCodeHash: factory.INIT_CODE_PAIR_HASH(),
            feeToSetter: feeToSetter,
            chainId: block.chainid,
            timestamp: block.timestamp
        });

        // Log summary
        _logDeploymentSummary(deployment);

        // Save deployment info to file
        _saveDeploymentInfo(deployment);

        return deployment;
    }

    function _logDeploymentSummary(Deployment memory deployment) internal pure {
        console2.log("\n====================================");
        console2.log("Deployment Summary");
        console2.log("====================================");
        console2.log("WETH:", deployment.weth);
        console2.log("Factory:", deployment.factory);
        console2.log("Router:", deployment.router);
        console2.log("Init Code Hash:", vm.toString(deployment.initCodeHash));
        console2.log("Fee To Setter:", deployment.feeToSetter);
        console2.log("Chain ID:", deployment.chainId);
        console2.log("====================================");
        console2.log("\nNext Steps:");
        console2.log("1. Verify contracts on block explorer");
        console2.log("2. Create initial pairs using CreatePair script");
        console2.log("3. Add liquidity to pairs");
        console2.log("====================================");
    }

    function _saveDeploymentInfo(Deployment memory deployment) internal {
        string memory chainIdStr = vm.toString(deployment.chainId);
        string memory fileName = string(
            abi.encodePacked("deployments/", chainIdStr, ".json")
        );

        string memory json = string(
            abi.encodePacked(
                "{\n",
                '  "weth": "',
                vm.toString(deployment.weth),
                '",\n',
                '  "factory": "',
                vm.toString(deployment.factory),
                '",\n',
                '  "router": "',
                vm.toString(deployment.router),
                '",\n',
                '  "initCodeHash": "',
                vm.toString(deployment.initCodeHash),
                '",\n',
                '  "feeToSetter": "',
                vm.toString(deployment.feeToSetter),
                '",\n',
                '  "chainId": ',
                chainIdStr,
                ",\n",
                '  "timestamp": ',
                vm.toString(deployment.timestamp),
                "\n",
                "}"
            )
        );

        vm.writeFile(fileName, json);
        console2.log("\nDeployment info saved to:", fileName);
    }
}

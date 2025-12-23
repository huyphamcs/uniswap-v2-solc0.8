// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {Script, console2} from "forge-std/Script.sol";
import {Factory} from "../src/Factory.sol";
import {IERC20} from "../src/interfaces/IERC20.sol";

/**
 * @title CreatePair
 * @notice Helper script to create trading pairs
 * @dev Run with: forge script script/CreatePair.s.sol:CreatePair --rpc-url <network> --broadcast
 *
 * @custom:env FACTORY_ADDRESS - Address of the deployed Factory contract (required)
 * @custom:env TOKEN_A - Address of first token (required)
 * @custom:env TOKEN_B - Address of second token (required)
 */
contract CreatePair is Script {
    function run() external returns (address pair) {
        address factoryAddr = vm.envAddress("FACTORY_ADDRESS");
        address tokenA = vm.envAddress("TOKEN_A");
        address tokenB = vm.envAddress("TOKEN_B");

        return run(factoryAddr, tokenA, tokenB);
    }

    function run(
        address factoryAddr,
        address tokenA,
        address tokenB
    ) public returns (address pair) {
        require(factoryAddr != address(0), "Factory address required");
        require(tokenA != address(0), "Token A address required");
        require(tokenB != address(0), "Token B address required");
        require(tokenA != tokenB, "Tokens must be different");

        Factory factory = Factory(factoryAddr);

        // Check if pair already exists
        address existingPair = factory.getPair(tokenA, tokenB);
        if (existingPair != address(0)) {
            console2.log("Pair already exists at:", existingPair);
            return existingPair;
        }

        // Get token info for logging
        string memory symbolA = _getTokenSymbol(tokenA);
        string memory symbolB = _getTokenSymbol(tokenB);

        console2.log("====================================");
        console2.log("Creating Pair");
        console2.log("====================================");
        console2.log("Factory:", factoryAddr);
        console2.log("Token A:", tokenA);
        console2.log("Symbol A:", symbolA);
        console2.log("Token B:", tokenB);
        console2.log("Symbol B:", symbolB);

        vm.startBroadcast();

        // Create pair
        pair = factory.createPair(tokenA, tokenB);

        vm.stopBroadcast();

        console2.log("\nPair created successfully!");
        console2.log("Pair Address:", pair);
        console2.log("Trading pair:");
        console2.log("  -", symbolA);
        console2.log("  -", symbolB);
        console2.log("====================================");

        return pair;
    }

    /**
     * @notice Attempts to get token symbol, returns address as string if it fails
     */
    function _getTokenSymbol(
        address token
    ) internal view returns (string memory) {
        try IERC20(token).symbol() returns (string memory symbol) {
            return symbol;
        } catch {
            return vm.toString(token);
        }
    }
}

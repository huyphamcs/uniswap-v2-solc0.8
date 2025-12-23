// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {IPair} from "../interfaces/IPair.sol";

/**
 * @title Library
 * @notice Core library for Uniswap V2 AMM calculations and utilities
 * @dev Provides functions for price quotes, swap calculations, and pair address computation
 *
 * @custom:formula Constant Product: x * y = k (where x and y are reserve amounts)
 * @custom:fee 0.3% swap fee (997/1000 of input goes to reserves, 3/1000 is fee)
 */
library Library {
    /**
     * @notice Sorts two token addresses in ascending order
     * @dev Used to ensure consistent token ordering in pairs (token0 < token1)
     * @dev This standardization allows efficient lookup in both directions
     * @param tokenA First token address
     * @param tokenB Second token address
     * @return token0 The smaller address
     * @return token1 The larger address
     *
     * @custom:throws "IDENTICAL_ADDRESSES" if tokenA == tokenB
     * @custom:throws "ZERO_ADDRESS" if token0 would be address(0)
     */
    function sortTokens(
        address tokenA,
        address tokenB
    ) internal pure returns (address token0, address token1) {
        require(tokenA != tokenB, "UniswapV2Library: IDENTICAL_ADDRESSES");
        (token0, token1) = tokenA < tokenB
            ? (tokenA, tokenB)
            : (tokenB, tokenA);
        require(token0 != address(0), "UniswapV2Library: ZERO_ADDRESS");
    }

    /**
     * @notice Calculates the CREATE2 address for a pair without making external calls
     * @dev Uses deterministic CREATE2 deployment to predict pair addresses off-chain
     * @dev Formula: address = keccak256(0xff ++ factory ++ salt ++ initCodeHash)[12:]
     * @param factory The factory contract address
     * @param tokenA First token address
     * @param tokenB Second token address
     * @return pair The deterministic pair address
     *
     * @custom:warning The init code hash must match Factory.INIT_CODE_PAIR_HASH
     * @custom:salt keccak256(abi.encodePacked(token0, token1))
     * @custom:init-code-hash 0x0c71a63bee5f098853374e0ab3678df95dd1aed88924a8f166b7c101bf168fa9"
     */
    function pairFor(
        address factory,
        address tokenA,
        address tokenB
    ) internal pure returns (address pair) {
        (address token0, address token1) = sortTokens(tokenA, tokenB);
        pair = address(
            uint160(
                // cast down to 160 bits (address)
                uint256(
                    keccak256(
                        abi.encodePacked(
                            hex"ff",
                            factory,
                            keccak256(abi.encodePacked(token0, token1)),
                            hex"0c71a63bee5f098853374e0ab3678df95dd1aed88924a8f166b7c101bf168fa9"
                        )
                    )
                )
            )
        );
    }

    /**
     * @notice Fetches and sorts the reserves for a pair
     * @dev Calls the pair contract and returns reserves in the order of input tokens
     * @param factory The factory contract address
     * @param tokenA First token address
     * @param tokenB Second token address
     * @return reserveA Reserve amount for tokenA
     * @return reserveB Reserve amount for tokenB
     *
     * @custom:example If tokenA is token1 in the pair, reserves are swapped
     */
    function getReserves(
        address factory,
        address tokenA,
        address tokenB
    ) internal view returns (uint256 reserveA, uint256 reserveB) {
        (address token0, ) = sortTokens(tokenA, tokenB);
        (uint256 reserve0, uint256 reserve1, ) = IPair(
            pairFor(factory, tokenA, tokenB)
        ).getReserves();
        (reserveA, reserveB) = tokenA == token0
            ? (reserve0, reserve1)
            : (reserve1, reserve0);
    }

    /**
     * @notice Given some amount of an asset and pair reserves, returns equivalent amount of the other asset
     * @dev Used for calculating how much of tokenB is needed when providing amountA of tokenA
     * @dev Formula: amountB = amountA * reserveB / reserveA
     * @param amountA Amount of asset A
     * @param reserveA Reserve of asset A
     * @param reserveB Reserve of asset B
     * @return amountB Equivalent amount of asset B
     *
     * @custom:formula amountB = (amountA * reserveB) / reserveA
     * @custom:throws "INSUFFICIENT_AMOUNT" if amountA is 0
     * @custom:throws "INSUFFICIENT_LIQUIDITY" if reserves are 0
     */
    function quote(
        uint256 amountA,
        uint256 reserveA,
        uint256 reserveB
    ) internal pure returns (uint256 amountB) {
        require(amountA > 0, "UniswapV2Library: INSUFFICIENT_AMOUNT");
        require(
            reserveA > 0 && reserveB > 0,
            "UniswapV2Library: INSUFFICIENT_LIQUIDITY"
        );
        amountB = (amountA * reserveB) / reserveA;
    }

    /**
     * @notice Given an input amount and pair reserves, returns the maximum output amount
     * @dev Applies 0.3% fee to input amount before calculating output
     * @dev Formula: amountOut = (amountIn * 997 * reserveOut) / (reserveIn * 1000 + amountIn * 997)
     * @param amountIn Amount of input asset
     * @param reserveIn Reserve of input asset
     * @param reserveOut Reserve of output asset
     * @return amountOut Maximum output amount after fees
     *
     * @custom:formula Using constant product: (x + Δx * 0.997)(y - Δy) = xy
     * @custom:fee 0.3% fee means only 99.7% (997/1000) of input affects the price
     * @custom:throws "INSUFFICIENT_INPUT_AMOUNT" if amountIn is 0
     * @custom:throws "INSUFFICIENT_LIQUIDITY" if reserves are 0
     */
    function getAmountOut(
        uint256 amountIn,
        uint256 reserveIn,
        uint256 reserveOut
    ) internal pure returns (uint256 amountOut) {
        require(amountIn > 0, "UniswapV2Library: INSUFFICIENT_INPUT_AMOUNT");
        require(
            reserveIn > 0 && reserveOut > 0,
            "UniswapV2Library: INSUFFICIENT_LIQUIDITY"
        );
        uint256 amountInWithFee = amountIn * 997;
        uint256 numerator = amountInWithFee * reserveOut;
        uint256 denominator = (reserveIn * 1000) + amountInWithFee;
        amountOut = numerator / denominator;
    }

    /**
     * @notice Given an output amount and pair reserves, returns required input amount
     * @dev Reverse calculation of getAmountOut, includes 0.3% fee
     * @dev Formula: amountIn = (reserveIn * amountOut * 1000) / ((reserveOut - amountOut) * 997) + 1
     * @param amountOut Desired output amount
     * @param reserveIn Reserve of input asset
     * @param reserveOut Reserve of output asset
     * @return amountIn Required input amount (including fees)
     *
     * @custom:formula Derived from constant product with fee consideration
     * @custom:rounding Adds 1 to round up and prevent rounding errors favoring traders
     * @custom:throws "INSUFFICIENT_OUTPUT_AMOUNT" if amountOut is 0
     * @custom:throws "INSUFFICIENT_LIQUIDITY" if reserves are 0
     */
    function getAmountIn(
        uint256 amountOut,
        uint256 reserveIn,
        uint256 reserveOut
    ) internal pure returns (uint256 amountIn) {
        require(amountOut > 0, "UniswapV2Library: INSUFFICIENT_OUTPUT_AMOUNT");
        require(
            reserveIn > 0 && reserveOut > 0,
            "UniswapV2Library: INSUFFICIENT_LIQUIDITY"
        );
        uint256 numerator = reserveIn * amountOut * 1000;
        uint256 denominator = (reserveOut - amountOut) * 997;
        amountIn = (numerator / denominator) + 1; //its a way of rounding errors
    }

    /**
     * @notice Performs chained getAmountOut calculations for multi-hop swaps
     * @dev Calculates output amounts for each hop in a swap path
     * @param factory The factory contract address
     * @param amountIn Input amount for the first swap
     * @param path Array of token addresses representing the swap path
     * @return amounts Array of amounts for each step (including input)
     *
     * @custom:example path [DAI, WETH, USDC] swaps DAI → WETH → USDC
     * @custom:example amounts[0] is input DAI, amounts[1] is intermediate WETH, amounts[2] is output USDC
     * @custom:throws "INVALID_PATH" if path length < 2
     */
    function getAmountsOut(
        address factory,
        uint256 amountIn,
        address[] memory path
    ) internal view returns (uint256[] memory amounts) {
        require(path.length >= 2, "UniswapV2Library: INVALID_PATH");
        amounts = new uint256[](path.length);
        amounts[0] = amountIn;
        for (uint256 i; i < path.length - 1; i++) {
            (uint256 reserveIn, uint256 reserveOut) = getReserves(
                factory,
                path[i],
                path[i + 1]
            );
            amounts[i + 1] = getAmountOut(amounts[i], reserveIn, reserveOut);
        }
    }

    /**
     * @notice Performs chained getAmountIn calculations for multi-hop swaps
     * @dev Calculates required input amounts working backwards from desired output
     * @param factory The factory contract address
     * @param amountOut Desired output amount for the final swap
     * @param path Array of token addresses representing the swap path
     * @return amounts Array of amounts for each step (including output)
     *
     * @custom:example path [DAI, WETH, USDC] with amountOut 100 USDC
     * @custom:example amounts[2] = 100 USDC (output), amounts[1] = required WETH, amounts[0] = required DAI
     * @custom:throws "INVALID_PATH" if path length < 2
     */
    function getAmountsIn(
        address factory,
        uint256 amountOut,
        address[] memory path
    ) internal view returns (uint256[] memory amounts) {
        require(path.length >= 2, "UniswapV2Library: INVALID_PATH");
        amounts = new uint256[](path.length);
        amounts[amounts.length - 1] = amountOut;
        for (uint256 i = path.length - 1; i > 0; i--) {
            (uint256 reserveIn, uint256 reserveOut) = getReserves(
                factory,
                path[i - 1],
                path[i]
            );
            amounts[i - 1] = getAmountIn(amounts[i], reserveIn, reserveOut);
        }
    }
}

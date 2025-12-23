// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {Test, console2} from "forge-std/Test.sol";
import {Library} from "../src/libraries/Library.sol";
import {Factory} from "../src/Factory.sol";
import {Pair} from "../src/Pair.sol";
import {ERC20} from "./mocks/ERC20.sol";

contract LibraryTest is Test {
    Factory public factory;
    ERC20 public tokenA;
    ERC20 public tokenB;

    function setUp() public {
        factory = new Factory(address(this));
        tokenA = new ERC20("Token A", "TKA", 18);
        tokenB = new ERC20("Token B", "TKB", 18);
    }

    function test_PairFor() public {
        address pair = factory.createPair(address(tokenA), address(tokenB));
        address calculatedPair = Library.pairFor(address(factory), address(tokenA), address(tokenB));
        assertEq(calculatedPair, pair);
    }

    function test_Quote() public {
        uint256 amountA = 100 ether;
        uint256 reserveA = 1000 ether;
        uint256 reserveB = 2000 ether;
        
        uint256 amountB = Library.quote(amountA, reserveA, reserveB);
        assertEq(amountB, 200 ether);
    }

    function test_GetAmountOut() public {
        uint256 amountIn = 100 ether;
        uint256 reserveIn = 1000 ether;
        uint256 reserveOut = 2000 ether;
        
        uint256 amountOut = Library.getAmountOut(amountIn, reserveIn, reserveOut);
        // Should be less than 200 ether due to 0.3% fee
        // Actual value: ~181.32 ether (100 * 997 * 2000 / (1000 * 1000 + 100 * 997))
        assertLt(amountOut, 200 ether);
        assertGt(amountOut, 180 ether);
    }

    function test_GetAmountIn() public {
        uint256 amountOut = 100 ether;
        uint256 reserveIn = 1000 ether;
        uint256 reserveOut = 2000 ether;
        
        uint256 amountIn = Library.getAmountIn(amountOut, reserveIn, reserveOut);
        // Should be more than 50 ether due to 0.3% fee
        // Actual value: ~52.79 ether (1000 * 100 * 1000 / ((2000 - 100) * 997) + 1)
        assertGt(amountIn, 50 ether);
        assertLt(amountIn, 53 ether);
    }

    function test_GetAmountsOut() public {
        ERC20 tokenC = new ERC20("Token C", "TKC", 18);
        address pairAB = factory.createPair(address(tokenA), address(tokenB));
        address pairBC = factory.createPair(address(tokenB), address(tokenC));
        
        // Add liquidity to pairs - need to mint tokens first
        tokenA.mint(address(this), 2000 ether);
        tokenB.mint(address(this), 4000 ether);
        tokenC.mint(address(this), 2000 ether);
        
        // Add liquidity to pair AB
        tokenA.transfer(pairAB, 1000 ether);
        tokenB.transfer(pairAB, 2000 ether);
        Pair(pairAB).mint(address(this));
        
        // Add liquidity to pair BC  
        tokenB.transfer(pairBC, 2000 ether);
        tokenC.transfer(pairBC, 2000 ether);
        Pair(pairBC).mint(address(this));
        
        address[] memory path = new address[](3);
        path[0] = address(tokenA);
        path[1] = address(tokenB);
        path[2] = address(tokenC);
        
        uint256[] memory amounts = Library.getAmountsOut(
            address(factory),
            100 ether,
            path
        );
        
        assertEq(amounts.length, 3);
        assertEq(amounts[0], 100 ether);
        assertGt(amounts[1], 0);
        assertGt(amounts[2], 0);
    }
}


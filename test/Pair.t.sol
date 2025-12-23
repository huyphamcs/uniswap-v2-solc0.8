// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {Test, console2} from "forge-std/Test.sol";
import {Factory} from "../src/Factory.sol";
import {Pair} from "../src/Pair.sol";
import {ERC20} from "./mocks/ERC20.sol";

contract PairTest is Test {
    Factory public factory;
    Pair public pair;
    ERC20 public token0;
    ERC20 public token1;
    address public user = address(1);

    function setUp() public {
        factory = new Factory(address(this));
        
        ERC20 tokenA = new ERC20("Token A", "TKA", 18);
        ERC20 tokenB = new ERC20("Token B", "TKB", 18);
        
        address pairAddress = factory.createPair(address(tokenA), address(tokenB));
        pair = Pair(pairAddress);
        
        // Determine token0 and token1
        (address t0, address t1) = address(tokenA) < address(tokenB)
            ? (address(tokenA), address(tokenB))
            : (address(tokenB), address(tokenA));
        
        token0 = ERC20(t0);
        token1 = ERC20(t1);
        
        // Setup user with tokens
        token0.mint(user, 1000 ether);
        token1.mint(user, 1000 ether);
    }

    function test_Mint() public {
        uint256 amount0 = 100 ether;
        uint256 amount1 = 200 ether;
        
        vm.startPrank(user);
        token0.transfer(address(pair), amount0);
        token1.transfer(address(pair), amount1);
        uint256 liquidity = pair.mint(user);
        vm.stopPrank();
        
        assertGt(liquidity, 0);
        assertEq(pair.balanceOf(user), liquidity);
        (uint112 reserve0, uint112 reserve1, ) = pair.getReserves();
        assertEq(reserve0, amount0);
        assertEq(reserve1, amount1);
    }

    function test_MintRevertsIfInsufficientLiquidity() public {
        vm.startPrank(user);
        token0.transfer(address(pair), 1);
        token1.transfer(address(pair), 1);
        vm.expectRevert(Pair.InsufficientLiquidityMinted.selector);
        pair.mint(user);
        vm.stopPrank();
    }

    function test_Burn() public {
        // First mint
        uint256 amount0 = 100 ether;
        uint256 amount1 = 200 ether;
        
        vm.startPrank(user);
        token0.transfer(address(pair), amount0);
        token1.transfer(address(pair), amount1);
        uint256 liquidity = pair.mint(user);
        
        // Then burn
        pair.transfer(address(pair), liquidity);
        (uint256 amount0Out, uint256 amount1Out) = pair.burn(user);
        vm.stopPrank();
        
        assertGt(amount0Out, 0);
        assertGt(amount1Out, 0);
    }

    function test_Swap() public {
        // Add liquidity first
        uint256 amount0 = 100 ether;
        uint256 amount1 = 200 ether;
        
        vm.startPrank(user);
        token0.transfer(address(pair), amount0);
        token1.transfer(address(pair), amount1);
        pair.mint(user);
        
        // Perform swap
        uint256 amount0In = 10 ether;
        token0.transfer(address(pair), amount0In);
        pair.swap(0, 18 ether, user, "");
        vm.stopPrank();
        
        (uint112 reserve0, uint112 reserve1, ) = pair.getReserves();
        assertGt(reserve0, amount0);
        assertLt(reserve1, amount1);
    }

    function test_SwapRevertsIfInsufficientLiquidity() public {
        vm.startPrank(user);
        vm.expectRevert(Pair.InsufficientLiquidity.selector);
        pair.swap(100 ether, 0, user, "");
        vm.stopPrank();
    }

    function test_Sync() public {
        // Add some tokens directly to pair
        vm.startPrank(user);
        token0.transfer(address(pair), 50 ether);
        token1.transfer(address(pair), 50 ether);
        pair.sync();
        vm.stopPrank();
        
        (uint112 reserve0, uint112 reserve1, ) = pair.getReserves();
        assertEq(reserve0, 50 ether);
        assertEq(reserve1, 50 ether);
    }
}


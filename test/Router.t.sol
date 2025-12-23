// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {Test, console2} from "forge-std/Test.sol";
import {Factory} from "../src/Factory.sol";
import {Router} from "../src/Router.sol";
import {WETH} from "../src/WETH.sol";
import {ERC20} from "./mocks/ERC20.sol";

contract RouterTest is Test {
    Factory public factory;
    Router public router;
    WETH public weth;
    ERC20 public token;
    address public user = address(1);

    function setUp() public {
        factory = new Factory(address(this));
        weth = new WETH();
        router = new Router(address(factory), address(weth));
        token = new ERC20("Test Token", "TEST", 18);
        
        // Setup user with tokens
        token.mint(user, 1000 ether);
        vm.deal(user, 1000 ether);
    }

    function test_AddLiquidity() public {
        uint256 amountToken = 100 ether;
        uint256 amountETH = 50 ether;
        
        vm.startPrank(user);
        token.approve(address(router), amountToken);
        (uint256 amountTokenActual, uint256 amountETHActual, uint256 liquidity) = router.addLiquidityETH{value: amountETH}(
            address(token),
            amountToken,
            0,
            0,
            user,
            block.timestamp
        );
        vm.stopPrank();
        
        address pair = factory.getPair(address(token), address(weth));
        assertTrue(pair != address(0));
        assertGt(liquidity, 0);
        assertEq(amountTokenActual, amountToken);
        assertEq(amountETHActual, amountETH);
    }

    function test_SwapExactETHForTokens() public {
        // First add liquidity
        vm.startPrank(user);
        token.approve(address(router), 100 ether);
        router.addLiquidityETH{value: 50 ether}(
            address(token),
            100 ether,
            0,
            0,
            user,
            block.timestamp
        );
        
        uint256 balanceBefore = token.balanceOf(user);
        
        // Then swap
        address[] memory path = new address[](2);
        path[0] = address(weth);
        path[1] = address(token);
        
        router.swapExactETHForTokens{value: 10 ether}(
            0,
            path,
            user,
            block.timestamp
        );
        vm.stopPrank();
        
        assertGt(token.balanceOf(user), balanceBefore);
    }

    function test_SwapExactTokensForETH() public {
        // First add liquidity
        vm.startPrank(user);
        token.approve(address(router), 100 ether);
        router.addLiquidityETH{value: 50 ether}(
            address(token),
            100 ether,
            0,
            0,
            user,
            block.timestamp
        );
        
        uint256 ethBalanceBefore = user.balance;
        
        // Then swap
        address[] memory path = new address[](2);
        path[0] = address(token);
        path[1] = address(weth);
        
        token.approve(address(router), 10 ether);
        router.swapExactTokensForETH(
            10 ether,
            0,
            path,
            user,
            block.timestamp
        );
        vm.stopPrank();
        
        assertGt(user.balance, ethBalanceBefore);
    }

    function test_RemoveLiquidity() public {
        // Add liquidity
        vm.startPrank(user);
        token.approve(address(router), 100 ether);
        router.addLiquidityETH{value: 50 ether}(
            address(token),
            100 ether,
            0,
            0,
            user,
            block.timestamp
        );
        
        address pair = factory.getPair(address(token), address(weth));
        uint256 liquidity = ERC20(pair).balanceOf(user);
        
        // Remove liquidity
        ERC20(pair).approve(address(router), liquidity);
        router.removeLiquidityETH(
            address(token),
            liquidity,
            0,
            0,
            user,
            block.timestamp
        );
        vm.stopPrank();
        
        assertEq(ERC20(pair).balanceOf(user), 0);
    }
}


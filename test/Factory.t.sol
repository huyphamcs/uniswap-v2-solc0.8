// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {Test, console2} from "forge-std/Test.sol";
import {Factory} from "../src/Factory.sol";
import {Pair} from "../src/Pair.sol";
import {ERC20} from "./mocks/ERC20.sol";

contract FactoryTest is Test {
    Factory public factory;
    ERC20 public tokenA;
    ERC20 public tokenB;
    address public feeToSetter = address(1);

    function setUp() public {
        factory = new Factory(feeToSetter);
        tokenA = new ERC20("Token A", "TKA", 18);
        tokenB = new ERC20("Token B", "TKB", 18);
    }

    function test_CreatePair() public {
        address pair = factory.createPair(address(tokenA), address(tokenB));
        
        assertTrue(pair != address(0));
        assertEq(factory.getPair(address(tokenA), address(tokenB)), pair);
        assertEq(factory.getPair(address(tokenB), address(tokenA)), pair);
        assertEq(factory.allPairsLength(), 1);
        assertEq(factory.allPairs(0), pair);
    }

    function test_CreatePairRevertsIfIdentical() public {
        vm.expectRevert(Factory.IdenticalAddresses.selector);
        factory.createPair(address(tokenA), address(tokenA));
    }

    function test_CreatePairRevertsIfZeroAddress() public {
        vm.expectRevert(Factory.ZeroAddress.selector);
        factory.createPair(address(0), address(tokenA));
    }

    function test_CreatePairRevertsIfPairExists() public {
        factory.createPair(address(tokenA), address(tokenB));
        vm.expectRevert(Factory.PairExists.selector);
        factory.createPair(address(tokenA), address(tokenB));
    }

    function test_SetFeeTo() public {
        address newFeeTo = address(2);
        vm.prank(feeToSetter);
        factory.setFeeTo(newFeeTo);
        assertEq(factory.feeTo(), newFeeTo);
    }

    function test_SetFeeToRevertsIfNotFeeToSetter() public {
        vm.expectRevert(Factory.Forbidden.selector);
        factory.setFeeTo(address(2));
    }

    function test_SetFeeToSetter() public {
        address newFeeToSetter = address(3);
        vm.prank(feeToSetter);
        factory.setFeeToSetter(newFeeToSetter);
        assertEq(factory.feeToSetter(), newFeeToSetter);
    }

    function test_InitCodePairHash() public view {
        bytes32 expectedHash = keccak256(abi.encodePacked(type(Pair).creationCode));
        assertEq(factory.INIT_CODE_PAIR_HASH(), expectedHash);
    }
}


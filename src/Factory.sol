// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import "./interfaces/IFactory.sol";
import {IPair, Pair} from "./Pair.sol";

contract Factory is IFactory {
    error IdenticalAddresses();
    error ZeroAddress();
    error PairExists();
    error Forbidden();

    /// @notice Address that receives protocol fees (if enabled)
    address public feeTo;

    /// @notice Address authorized to change feeTo address
    address public feeToSetter; 

    /// @notice Keccak256 hash of pair contract bytecode, used for address prediction
    bytes32 public constant INIT_CODE_PAIR_HASH =
        keccak256(abi.encodePacked(type(Pair).creationCode));

    /// @notice Maps token pairs to their corresponding pair contract address
    /// @dev getPair[tokenA][tokenB] and getPair[tokenB][tokenA] return the same address
    mapping(address => mapping(address => address)) public getPair;

    /// @notice Array of all created pair addresses
    address[] public allPairs;

    /**
     * @notice Initializes the factory with a fee setter
     * @param _feeToSetter Address that can update the fee recipient
     */
    constructor(address _feeToSetter) {
        feeToSetter = _feeToSetter;
    }

    /**
     * @notice Returns the total number of pairs created
     * @return Total count of trading pairs
     */
    function allPairsLength() external view returns (uint256) {
        return allPairs.length;
    }

    /**
     * @notice Creates a new trading pair for two tokens
     * @dev Uses CREATE2 for deterministic address generation
     * @param tokenA Address of first token
     * @param tokenB Address of second token
     * @return pair Address of the newly created pair contract
     */
    function createPair(
        address tokenA,
        address tokenB
    ) external returns (address pair) {
        // Validate tokens are different
        if (tokenA == tokenB) revert IdenticalAddresses();

        // Sort tokens to ensure consistent ordering (token0 < token1)
        (address token0, address token1) = tokenA < tokenB
            ? (tokenA, tokenB)
            : (tokenB, tokenA);

        // Ensure neither token is the zero address
        if (token0 == address(0)) revert ZeroAddress();

        // If the pair does not exist, the value from the mapping should be address(0) (the default value)
        if (getPair[token0][token1] != address(0)) revert PairExists();

        // Get pair contract bytecode
        bytes memory bytecode = type(Pair).creationCode;

        // Generate deterministic salt from sorted token addresses
        bytes32 salt = keccak256(abi.encodePacked(token0, token1));

        // Deploy pair contract using CREATE2 for deterministic address
        assembly {
            pair := create2(0, add(bytecode, 32), mload(bytecode), salt)
        }

        // Initialize the pair with token addresses
        IPair(pair).initialize(token0, token1);

        // Store pair address in both directions for easy lookup
        getPair[token0][token1] = pair;
        getPair[token1][token0] = pair;

        // Add to array of all pairs
        allPairs.push(pair);

        // Emit creation event
        emit PairCreated(token0, token1, pair, allPairs.length);
    }

    /**
     * @notice Updates the address that receives protocol fees
     * @dev Only callable by feeToSetter
     * @param _feeTo New fee recipient address (address(0) to disable fees)
     */
    function setFeeTo(address _feeTo) external {
        if (msg.sender != feeToSetter) revert Forbidden();
        feeTo = _feeTo;
    }

    /**
     * @notice Updates the address authorized to change fee settings
     * @dev Only callable by current feeToSetter
     * @param _feeToSetter New fee setter address
     */
    function setFeeToSetter(address _feeToSetter) external {
        if (msg.sender != feeToSetter) revert Forbidden();
        feeToSetter = _feeToSetter;
    }
}

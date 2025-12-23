// SPDX-License-Identifier: GPL-3.0-or-later

pragma solidity ^0.8.4;

import {IUniswapV2ERC20} from "./interfaces/IUniswapV2ERC20.sol";

/**
 * @title UniswapV2ERC20
 * @notice ERC20 token implementation with EIP-2612 permit functionality
 * @dev Used as the base contract for liquidity pool tokens (LP tokens)
 *
 * @custom:security Implements EIP-712 for typed structured data hashing
 * @custom:feature Gas-less approvals via EIP-2612 permit signatures
 */
contract UniswapV2ERC20 is IUniswapV2ERC20 {
    /// @notice Thrown when permit deadline has passed
    error Expired();

    /// @notice Thrown when permit signature is invalid
    error InvalidSignature();

    /// @notice Token name
    string public constant override name = "Uniswap V2";

    /// @notice Token symbol
    string public constant override symbol = "UNI-V2";

    /// @notice Token decimals
    uint8 public constant override decimals = 18;

    /// @notice Total token supply
    uint256 public override totalSupply;

    /// @notice Mapping of account balances
    mapping(address => uint256) public override balanceOf;

    /// @notice Mapping of spending allowances
    mapping(address => mapping(address => uint256)) public override allowance;

    /// @notice EIP-712 domain separator for permit signatures
    /// @dev Prevents signature replay across different chains and contracts
    bytes32 public override DOMAIN_SEPARATOR;

    /// @notice EIP-2612 permit typehash
    /// @dev keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)")
    bytes32 public constant override PERMIT_TYPEHASH =
        0x6e71edae12b1b97f4d1f60370fef10105fa2faae0126114a169c64845d6126c9;

    /// @notice Mapping of nonces for permit signatures
    /// @dev Prevents replay attacks by tracking used nonces per address
    mapping(address => uint256) public override nonces;

    /**
     * @notice Initializes the EIP-712 domain separator
     * @dev Domain separator includeschain ID to prevent cross-chain replay
     */
    constructor() {
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                keccak256(
                    "EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"
                ),
                keccak256(bytes(name)),
                keccak256(bytes("1")),
                block.chainid,
                address(this)
            )
        );
    }

    /**
     * @notice Mints tokens to an address
     * @dev Internal function, only callable by inheriting contracts
     * @param to The address to mint tokens to
     * @param value The amount of tokens to mint
     */
    function _mint(address to, uint256 value) internal {
        totalSupply += value;
        balanceOf[to] += value;
        emit Transfer(address(0), to, value);
    }

    /**
     * @notice Burns tokens from an address
     * @dev Internal function, only callable by inheriting contracts
     * @param from The address to burn tokens from
     * @param value The amount of tokens to burn
     */
    function _burn(address from, uint256 value) internal {
        balanceOf[from] -= value;
        totalSupply -= value;
        emit Transfer(from, address(0), value);
    }

    /**
     * @notice Sets approval for a spender
     * @dev Internal function to update allowance mapping
     * @param owner The token owner
     * @param spender The address authorized to spend
     * @param value The approved amount
     */
    function _approve(address owner, address spender, uint256 value) private {
        allowance[owner][spender] = value;
        emit Approval(owner, spender, value);
    }

    /**
     * @notice Transfers tokens between addresses
     * @dev Internal function for token transfers
     * @param from The sender address
     * @param to The recipient address
     * @param value The amount to transfer
     */
    function _transfer(address from, address to, uint256 value) private {
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
    }

    /**
     * @notice Approves a spender to transfer tokens on behalf of the caller
     * @param spender The address authorized to spend
     * @param value The amount approved for spending
     * @return success Always returns true
     */
    function approve(
        address spender,
        uint256 value
    ) external override returns (bool) {
        _approve(msg.sender, spender, value);
        return true;
    }

    /**
     * @notice Transfers tokens to a recipient
     * @param to The recipient address
     * @param value The amount to transfer
     * @return success True if transfer succeeded
     */
    function transfer(
        address to,
        uint256 value
    ) external override returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    /**
     * @notice Transfers tokens from one address to another using allowance
     * @dev If allowance is max uint256, it is not decreased (gas optimization)
     * @param from The sender address
     * @param to The recipient address
     * @param value The amount to transfer
     * @return success True if transfer succeeded
     *
     * @custom:allowance Infinite approval (max uint256) is never decreased
     */
    function transferFrom(
        address from,
        address to,
        uint256 value
    ) external override returns (bool) {
        if (allowance[from][msg.sender] != type(uint256).max) {
            allowance[from][msg.sender] -= value;
        }
        _transfer(from, to, value);
        return true;
    }

    /**
     * @notice Approves spending via off-chain signature (EIP-2612)
     * @dev Allows users to approve without sending a transaction
     * @dev Uses EIP-712 typed structured data hashing for security
     * @param owner The token owner granting approval
     * @param spender The address being approved to spend
     * @param value The amount being approved
     * @param deadline The timestamp after which the permit is invalid
     * @param v The recovery byte of the signature
     * @param r The first 32 bytes of the signature
     * @param s The second 32 bytes of the signature
     *
     * @custom:security Signature must be created by the owner
     * @custom:security Nonce prevents replay attacks
     * @custom:throws Expired if block.timestamp > deadline
     * @custom:throws InvalidSignature if signature recovery fails or doesn't match owner
     *
     * @custom:example
     * // Owner signs off-chain
     * const signature = await owner.signTypedData(domain, types, message)
     * const { v, r, s } = ethers.utils.splitSignature(signature)
     * // Anyone can submit the permit transaction
     * await token.permit(owner, spender, value, deadline, v, r, s)
     */
    function permit(
        address owner,
        address spender,
        uint256 value,
        uint256 deadline,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external override {
        if (deadline < block.timestamp) revert Expired();
        bytes32 digest = keccak256(
            abi.encodePacked(
                "\x19\x01",
                DOMAIN_SEPARATOR,
                keccak256(
                    abi.encode(
                        PERMIT_TYPEHASH,
                        owner,
                        spender,
                        value,
                        nonces[owner]++,
                        deadline
                    )
                )
            )
        );
        address recoveredAddress = ecrecover(digest, v, r, s);
        if (recoveredAddress == address(0) || recoveredAddress != owner) {
            revert InvalidSignature();
        }
        _approve(owner, spender, value);
    }
}

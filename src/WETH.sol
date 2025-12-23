//SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {IWETH} from "./interfaces/IWETH.sol";

/**
 * @title WETH (Wrapped Ether)
 * @notice ERC20-compatible wrapper for Ether
 * @dev Allows Ether to be used in ERC20-based protocols and contracts
 *
 * @custom:security The total supply equals the contract's ETH balance
 * @custom:usage Send ETH via the receive() function or call deposit() to wrap ETH
 * @custom:usage Call withdraw() to unwrap WETH back to ETH
 */
contract WETH is IWETH {
    /// @notice Thrown when attempting to withdraw more than available balance
    /// @param available The amount available in the account
    /// @param required The amount requested to withdraw/transfer
    error InsufficientBalance(uint256 available, uint256 required);

    /// @notice Thrown when fallback is called with data (should use deposit instead)
    error UseDeposit();

    /// @notice Token name: "Wrapped Ether"
    string public constant NAME = "Wrapped Ether";

    /// @notice Token symbol: "WETH"
    string public constant SYMBOL = "WETH";

    /// @notice Token decimals: 18 (same as ETH)
    uint8 public constant DECIMALS = 18;

    /// @notice Emitted when approval is granted
    event Approval(
        address indexed owner,
        address indexed spender,
        uint256 value
    );

    /// @notice Emitted when ETH is deposited and WETH is minted
    event Deposit(address indexed to, uint256 value);

    /// @notice Emitted when tokens are transferred
    event Transfer(address indexed from, address indexed to, uint256 value);

    /// @notice Emitted when WETH is burned and ETH is withdrawn
    event Withdrawal(address indexed from, uint256 value);

    /// @notice Mapping of account balances
    mapping(address => uint256) public balanceOf;

    /// @notice Mapping of spending allowances
    mapping(address => mapping(address => uint256)) public allowances;

    /**
     * @notice Receives ETH and mints equivalent WETH
     * @dev Automatically called when ETH is sent to the contract
     */
    receive() external payable {
        deposit();
    }

    /**
     * @notice Rejects calls with data
     * @dev Use deposit() instead when sending ETH with data
     */
    fallback() external payable {
        revert UseDeposit();
    }

    /**
     * @notice Deposits ETH and mints equivalent WETH to the sender
     * @dev The amount of WETH minted equals msg.value
     */
    function deposit() public payable {
        balanceOf[msg.sender] += msg.value;

        emit Deposit(msg.sender, msg.value);
        emit Transfer(address(0), msg.sender, msg.value);
    }

    /**
     * @notice Burns WETH and withdraws equivalent ETH to the sender
     * @param amount The amount of WETH to burn and ETH to receive
     *
     * @custom:throws InsufficientBalance if amount exceeds balance
     * @custom:security Uses call to send ETH, forwarding all gas
     */
    function withdraw(uint256 amount) external {
        if (amount > balanceOf[msg.sender]) {
            revert InsufficientBalance({
                available: balanceOf[msg.sender],
                required: amount
            });
        }

        balanceOf[msg.sender] -= amount;
        emit Withdrawal(msg.sender, amount);
        emit Transfer(msg.sender, address(0), amount);

        (bool success, ) = msg.sender.call{value: amount}("");
        require(success, "WETH: withdraw failed");
    }

    /**
     * @notice Returns the total supply of WETH
     * @return The total supply equals the contract's ETH balance
     * @dev Total supply is always equal to address(this).balance
     */
    function totalSupply() external view returns (uint256) {
        return address(this).balance;
    }

    /**
     * @notice Approves a spender to transfer tokens on behalf of the caller
     * @param spender The address authorized to spend
     * @param amount The amount approved for spending
     * @return success Always returns true
     */
    function approve(address spender, uint256 amount) external returns (bool) {
        allowances[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    /**
     * @notice Transfers tokens to a recipient
     * @param to The recipient address
     * @param amount The amount to transfer
     * @return success True if transfer succeeded
     *
     * @custom:throws InsufficientBalance if amount exceeds sender's balance
     */
    function transfer(address to, uint256 amount) external returns (bool) {
        return transferFrom(msg.sender, to, amount);
    }

    /**
     * @notice Transfers tokens from one address to another
     * @dev If caller is not the owner, checks and updates allowance
     * @param from The sender address
     * @param to The recipient address
     * @param amount The amount to transfer
     * @return success True if transfer succeeded
     *
     * @custom:allowance If allowance is max uint256, it is not decreased
     * @custom:throws InsufficientBalance if amount exceeds balance or allowance
     */
    function transferFrom(
        address from,
        address to,
        uint256 amount
    ) public returns (bool) {
        if (amount > balanceOf[from]) {
            revert InsufficientBalance({
                available: balanceOf[from],
                required: amount
            });
        }

        if (from != msg.sender) {
            uint256 allowed = allowances[from][msg.sender];
            if (allowed != type(uint256).max) {
                if (amount > allowed) {
                    revert InsufficientBalance({
                        available: allowed,
                        required: amount
                    });
                }
                allowances[from][msg.sender] = allowed - amount;
            }
        }

        balanceOf[from] -= amount;
        balanceOf[to] += amount;

        emit Transfer(from, to, amount);
        return true;
    }
}

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

/**
 * @title TransferHelper
 * @notice Library providing safe wrappers for ERC20 and ETH transfers
 * @dev Handles tokens that don't strictly follow the ERC20 standard
 *
 * @custom:security Non-standard tokens may:
 * - Not return a boolean value (e.g., USDT)
 * - Return false instead of reverting on failure
 * - Have other unexpected behaviors
 *
 * This library ensures consistent behavior across all token implementations
 */
library TransferHelper {
    /**
     * @notice Safely approves token spending
     * @dev Uses low-level call to handle non-standard ERC20 implementations
     * @dev Succeeds if the call succeeds AND (returns nothing OR returns true)
     * @param token The token contract address
     * @param to The spender address to approve
     * @param value The amount to approve
     *
     * @custom:selector 0x095ea7b3 is approve(address,uint256)
     */
    function safeApprove(address token, address to, uint256 value) internal {
        // call token.approve(to, value)
        (bool success, bytes memory data) = token.call(
            abi.encodeWithSelector(0x095ea7b3, to, value)
        );
        require(
            success && (data.length == 0 || abi.decode(data, (bool))),
            "TransferHelper: APPROVE_FAILED"
        );
    }

    /**
     * @notice Safely transfers tokens
     * @dev Uses low-level call to handle non-standard ERC20 implementations
     * @dev Succeeds if the call succeeds AND (returns nothing OR returns true)
     * @param token The token contract address
     * @param to The recipient address
     * @param value The amount to transfer
     *
     * @custom:selector 0xa9059cbb is transfer(address,uint256)
     */
    function safeTransfer(address token, address to, uint256 value) internal {
        // call token.transfer(to, value)
        (bool success, bytes memory data) = token.call(
            abi.encodeWithSelector(0xa9059cbb, to, value)
        );
        require(
            success && (data.length == 0 || abi.decode(data, (bool))),
            "TransferHelper: TRANSFER_FAILED"
        );
    }

    /**
     * @notice Safely transfers tokens from one address to another
     * @dev Uses low-level call to handle non-standard ERC20 implementations
     * @dev Succeeds if the call succeeds AND (returns nothing OR returns true)
     * @param token The token contract address
     * @param from The sender address
     * @param to The recipient address
     * @param value The amount to transfer
     *
     * @custom:selector 0x23b872dd is transferFrom(address,address,uint256)
     */
    function safeTransferFrom(
        address token,
        address from,
        address to,
        uint256 value
    ) internal {
        // call token.transferFrom(from, to, value)
        (bool success, bytes memory data) = token.call(
            abi.encodeWithSelector(0x23b872dd, from, to, value)
        );
        require(
            success && (data.length == 0 || abi.decode(data, (bool))),
            "TransferHelper: TRANSFER_FROM_FAILED"
        );
    }

    /**
     * @notice Safely transfers ETH to an address
     * @dev Uses low-level call to send ETH
     * @param to The recipient address
     * @param value The amount of ETH to transfer (in wei)
     *
     * @custom:security This function forwards all available gas
     */
    function safeTransferETH(address to, uint256 value) internal {
        (bool success, ) = to.call{value: value}(new bytes(0));
        require(success, "TransferHelper: ETH_TRANSFER_FAILED");
    }
}

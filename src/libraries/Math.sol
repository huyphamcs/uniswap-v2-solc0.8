//SPDX-License-Identifier:MIT
pragma solidity ^0.8.4;

/**
 * @title Math
 * @notice Library for performing common mathematical operations
 * @dev Provides utility functions for minimum value selection and integer square root
 */
library Math {
    /**
     * @notice Returns the smaller of two numbers
     * @param x First number to compare
     * @param y Second number to compare
     * @return z The minimum of x and y
     */
    function min(uint256 x, uint256 y) internal pure returns (uint256 z) {
        z = x < y ? x : y;
    }

    /**
     * @notice Calculates the integer square root of a number using the Babylonian method
     * @dev Uses Newton's method (Babylonian method) for iterative approximation
     * @dev For y <= 3, returns simplified results: 0 for y=0, 1 for y=1,2,3
     * @dev For y > 3, iterates until convergence: x_{n+1} = (x_n + y/x_n) / 2
     * @param y The number to find the square root of
     * @return z The largest integer z such that z^2 <= y
     *
     * @custom:example sqrt(16) returns 4
     * @custom:example sqrt(17) returns 4 (integer square root)
     */
    function sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }
}

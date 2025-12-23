// SPDX-License-Identifier: GPL-3.0-or-later

pragma solidity ^0.8.4;

/**
 * @title UQ112x112
 * @notice Library for handling binary fixed-point numbers in Q112.112 format
 * @dev Implements Q notation for fractional arithmetic (https://en.wikipedia.org/wiki/Q_(number_format))
 *
 * @custom:format Q112.112 - 112 bits for integer part, 112 bits for fractional part
 * @custom:range [0, 2^112 - 1] for the integer part
 * @custom:resolution 1 / 2^112 (approximately 1.93e-34)
 * @custom:usage Used for price accumulation in Uniswap V2 pairs to maintain precision
 */
library UQ112x112 {
    /// @notice The scaling factor Q112 = 2^112
    /// @dev Used to convert between uint112 and UQ112x112 format
    uint224 constant Q112 = 2 ** 112;

    /**
     * @notice Encodes a uint112 as a UQ112x112 fixed-point number
     * @dev Multiplies the input by 2^112 to shift it into the integer portion
     * @dev This operation never overflows because uint112 * 2^112 fits in uint224
     * @param y The uint112 number to encode
     * @return z The encoded UQ112x112 number
     *
     * @custom:example encode(5) returns 5 * 2^112 = 25951318399933777469405315072
     */
    function encode(uint112 y) internal pure returns (uint224 z) {
        z = uint224(y) * Q112; // never overflows
    }

    /**
     * @notice Divides a UQ112x112 number by a uint112, returning a UQ112x112 result
     * @dev Performs division while maintaining the Q112.112 format
     * @dev The result remains in UQ112x112 format (scaled by 2^112)
     * @param x The UQ112x112 dividend
     * @param y The uint112 divisor
     * @return z The quotient in UQ112x112 format
     *
     * @custom:example If x represents price and y is time elapsed, result is average price
     */
    function uqdiv(uint224 x, uint112 y) internal pure returns (uint224 z) {
        z = x / uint224(y);
    }
}

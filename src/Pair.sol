// SPDX-License-Identifier: GPL-3.0-or-later

pragma solidity ^0.8.4;

import {IPair} from "./interfaces/IPair.sol";
import {UniswapV2ERC20} from "./UniswapV2ERC20.sol";
import {Math} from "./libraries/Math.sol";
import {UQ112x112} from "./libraries/UQ112x112.sol";
import {IERC20} from "./interfaces/IERC20.sol";
import {IFactory} from "./interfaces/IFactory.sol";
import {ICallee} from "./interfaces/ICallee.sol";

/**
 * @title Pair
 * @notice Uniswap V2 liquidity pool implementing constant product AMM
 * @dev Core pair contract for automated market making between two ERC20 tokens
 *
 * @custom:security Uses reentrancy lock on all state-changing functions
 * @custom:formula Constant Product: x * y = k (reserves must maintain this invariant)
 * @custom:fee 0.3% swap fee (0.25% to LPs, 0.05% optional protocol fee)
 * @custom:oracle Price accumulators enable TWAP (Time-Weighted Average Price) oracles
 * @custom:flash-swaps Supports flash swaps via callback mechanism
 */
contract Pair is IPair, UniswapV2ERC20 {
    using UQ112x112 for uint224;

    /// @notice Thrown when reentrancy is detected
    error Locked();

    /// @notice Thrown when caller is not authorized (e.g., not factory)
    error Forbidden();

    /// @notice Thrown when token transfer fails
    error TransferFailed();

    /// @notice Thrown when balance exceeds uint112 max
    error Overflow();

    /// @notice Thrown when minted liquidity is insufficient
    error InsufficientLiquidityMinted();

    /// @notice Thrown when burned liquidity returns zero tokens
    error InsufficientLiquidityBurned();

    /// @notice Thrown when swap output amount is zero
    error InsufficientOutputAmount();

    /// @notice Thrown when reserves are insufficient for operation
    error InsufficientLiquidity();

    /// @notice Thrown when swap recipient is one of the pair tokens
    error InvalidTo();

    /// @notice Thrown when swap has no input amount
    error InsufficientInputAmount();

    /// @notice Thrown when constant product invariant is violated
    /// @dev Ensures (x - 0.3% * x_in) * (y - 0.3% * y_in) >= x * y
    error K();

    /// @notice Minimum liquidity locked on first deposit
    /// @dev First 1000 LP tokens are burned to address(0) to prevent manipulation
    uint256 public constant override MINIMUM_LIQUIDITY = 10 ** 3;

    /// @notice Address of the factory contract that deployed this pair
    address public override factory;

    /// @notice Address of the first token (lexicographically smaller address)
    address public override token0;

    /// @notice Address of the second token (lexicographically larger address)
    address public override token1;

    /// @notice Reserve amount of token0
    /// @dev Packed with reserve1 and blockTimestampLast in a single storage slot
    uint112 private reserve0;

    /// @notice Reserve amount of token1
    /// @dev Packed with reserve0 and blockTimestampLast in a single storage slot
    uint112 private reserve1;

    /// @notice Timestamp of last reserve update (mod 2^32)
    /// @dev Packed with reserve0 and reserve1 in a single storage slot
    uint32 private blockTimestampLast;

    /// @notice Cumulative price of token0 in terms of token1
    /// @dev Used for TWAP oracles: price0 * timeElapsed accumulated over time
    /// @dev In UQ112x112 format scaled by time
    uint256 public override price0CumulativeLast;

    /// @notice Cumulative price of token1 in terms of token0
    /// @dev Used for TWAP oracles: price1 * timeElapsed accumulated over time
    /// @dev In UQ112x112 format scaled by time
    uint256 public override price1CumulativeLast;

    /// @notice Product of reserves as of the last liquidity event
    /// @dev Used to calculate protocol fees: k_last = reserve0 * reserve1
    /// @dev Only stored when protocol fee is enabled
    uint256 public override kLast;

    /// @notice Reentrancy lock status (1 = unlocked, 0 = locked)
    uint256 private unlocked = 1;
    /**
     * @notice Reentrancy guard modifier
     * @dev Prevents reentrant calls to protected functions
     */
    modifier lock() {
        if (unlocked != 1) revert Locked();
        unlocked = 0;
        _;
        unlocked = 1;
    }

    /**
     * @notice Get the current reserves and last block timestamp
     * @return _reserve0 Reserve of token0
     * @return _reserve1 Reserve of token1
     * @return _blockTimestampLast Last block timestamp when reserves were updated
     */
    function getReserves()
        public
        view
        override
        returns (
            uint112 _reserve0,
            uint112 _reserve1,
            uint32 _blockTimestampLast
        )
    {
        _reserve0 = reserve0;
        _reserve1 = reserve1;
        _blockTimestampLast = blockTimestampLast;
    }

    /**
     * @notice Safely transfers tokens handling non-standard ERC20 implementations
     * @dev Reverts if transfer fails or returns false
     * @param token The token contract address
     * @param to The recipient address
     * @param value The amount to transfer
     */
    function _safeTransfer(address token, address to, uint256 value) private {
        (bool success, bytes memory data) = token.call(
            abi.encodeWithSelector(IERC20.transfer.selector, to, value)
        );
        if (!success || (data.length > 0 && !abi.decode(data, (bool)))) {
            revert TransferFailed();
        }
    }

    /**
     * @notice Constructs the pair contract
     * @dev Sets factory address to deployer (should be the Factory contract)
     */
    constructor() {
        factory = msg.sender;
    }

    /**
     * @notice Initialize the pair with token addresses
     * @dev Called once by the factory at time of deployment
     * @param _token0 Address of token0 (must be < token1)
     * @param _token1 Address of token1 (must be > token0)
     */
    function initialize(address _token0, address _token1) external override {
        if (msg.sender != factory) revert Forbidden(); // sufficient check
        token0 = _token0;
        token1 = _token1;
    }

    /**
     * @notice Updates reserves and price accumulators
     * @dev Called after every liquidity or swap operation
     * @dev Updates price accumulators on the first call per block
     * @param balance0 Current balance of token0
     * @param balance1 Current balance of token1
     * @param _reserve0 Previous reserve of token0
     * @param _reserve1 Previous reserve of token1
     *
     * @custom:oracle Price accumulation formula:
     * price0CumulativeLast += (reserve1 / reserve0) * timeElapsed
     * price1CumulativeLast += (reserve0 / reserve1) * timeElapsed
     */
    function _update(
        uint256 balance0,
        uint256 balance1,
        uint112 _reserve0,
        uint112 _reserve1
    ) private {
        if (balance0 > type(uint112).max || balance1 > type(uint112).max) {
            revert Overflow();
        }
        uint32 blockTimestamp = uint32(block.timestamp % 2 ** 32);
        unchecked {
            uint32 timeElapsed = blockTimestamp - blockTimestampLast; // overflow is desired
            if (timeElapsed > 0 && _reserve0 != 0 && _reserve1 != 0) {
                // * never overflows, and + overflow is desired
                price0CumulativeLast +=
                    uint256(UQ112x112.encode(_reserve1).uqdiv(_reserve0)) *
                    timeElapsed;
                price1CumulativeLast +=
                    uint256(UQ112x112.encode(_reserve0).uqdiv(_reserve1)) *
                    timeElapsed;
            }
        }
        reserve0 = uint112(balance0);
        reserve1 = uint112(balance1);
        blockTimestampLast = blockTimestamp;
        emit Sync(reserve0, reserve1);
    }

    /**
     * @notice Mints protocol fee if enabled
     * @dev If fee is on, mints liquidity equivalent to 1/6th of growth in sqrt(k)
     * @dev Formula: fee = (totalSupply * (√k - √k_last)) / (5√k + √k_last)
     * @param _reserve0 Current reserve of token0
     * @param _reserve1 Current reserve of token1
     * @return feeOn True if protocol fee is enabled
     *
     * @custom:fee-split 1/6th of LP growth goes to protocol (0.05% of 0.3% swap fee)
     * @custom:formula Derives from: liquidity / (totalSupply + liquidity) = 1/6 * (√k - √k_last) / √k
     */
    function _mintFee(
        uint112 _reserve0,
        uint112 _reserve1
    ) private returns (bool feeOn) {
        address feeTo = IFactory(factory).feeTo();
        feeOn = feeTo != address(0);
        uint256 _kLast = kLast; // gas savings
        if (feeOn) {
            if (_kLast != 0) {
                uint256 rootK = Math.sqrt(uint256(_reserve0) * _reserve1);
                uint256 rootKLast = Math.sqrt(_kLast);
                if (rootK > rootKLast) {
                    uint256 numerator = totalSupply * (rootK - rootKLast);
                    uint256 denominator = rootK * 5 + rootKLast;
                    uint256 liquidity = numerator / denominator;
                    if (liquidity > 0) _mint(feeTo, liquidity);
                }
            }
        } else if (_kLast != 0) {
            kLast = 0;
        }
    }

    /**
     * @notice Mints liquidity tokens to the specified address
     * @dev This low-level function should be called from a contract which performs important safety checks
     * @param to Address to receive the liquidity tokens
     * @return liquidity Amount of liquidity tokens minted
     */
    function mint(
        address to
    ) external override lock returns (uint256 liquidity) {
        (uint112 _reserve0, uint112 _reserve1, ) = getReserves(); // gas savings
        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));
        uint256 amount0 = balance0 - _reserve0;
        uint256 amount1 = balance1 - _reserve1;

        bool feeOn = _mintFee(_reserve0, _reserve1);
        uint256 _totalSupply = totalSupply; // gas savings, must be defined here since totalSupply can update in _mintFee
        if (_totalSupply == 0) {
            uint256 sqrtK = Math.sqrt(amount0 * amount1);
            if (sqrtK <= MINIMUM_LIQUIDITY)
                revert InsufficientLiquidityMinted();
            liquidity = sqrtK - MINIMUM_LIQUIDITY;
            _mint(address(0), MINIMUM_LIQUIDITY); // permanently lock the first MINIMUM_LIQUIDITY tokens
        } else {
            liquidity = Math.min(
                (amount0 * _totalSupply) / _reserve0,
                (amount1 * _totalSupply) / _reserve1
            );
        }
        if (liquidity == 0) revert InsufficientLiquidityMinted();
        _mint(to, liquidity);

        _update(balance0, balance1, _reserve0, _reserve1);
        if (feeOn) kLast = uint256(reserve0) * reserve1; // reserve0 and reserve1 are up-to-date
        emit Mint(msg.sender, amount0, amount1);
    }

    /**
     * @notice Burns liquidity tokens and returns the underlying tokens
     * @dev This low-level function should be called from a contract which performs important safety checks
     * @param to Address to receive the underlying tokens
     * @return amount0 Amount of token0 returned
     * @return amount1 Amount of token1 returned
     */
    function burn(
        address to
    ) external override lock returns (uint256 amount0, uint256 amount1) {
        (uint112 _reserve0, uint112 _reserve1, ) = getReserves(); // gas savings
        address _token0 = token0; // gas savings
        address _token1 = token1; // gas savings
        uint256 balance0 = IERC20(_token0).balanceOf(address(this));
        uint256 balance1 = IERC20(_token1).balanceOf(address(this));
        uint256 liquidity = balanceOf[address(this)];

        bool feeOn = _mintFee(_reserve0, _reserve1);
        uint256 _totalSupply = totalSupply; // gas savings, must be defined here since totalSupply can update in _mintFee
        amount0 = (liquidity * balance0) / _totalSupply; // using balances ensures pro-rata distribution
        amount1 = (liquidity * balance1) / _totalSupply; // using balances ensures pro-rata distribution
        if (amount0 == 0 || amount1 == 0) revert InsufficientLiquidityBurned();
        _burn(address(this), liquidity);
        _safeTransfer(_token0, to, amount0);
        _safeTransfer(_token1, to, amount1);
        balance0 = IERC20(_token0).balanceOf(address(this));
        balance1 = IERC20(_token1).balanceOf(address(this));

        _update(balance0, balance1, _reserve0, _reserve1);
        if (feeOn) kLast = uint256(reserve0) * reserve1; // reserve0 and reserve1 are up-to-date
        emit Burn(msg.sender, amount0, amount1, to);
    }

    /**
     * @notice Swaps tokens in the pair
     * @dev This low-level function should be called from a contract which performs important safety checks
     * @param amount0Out Amount of token0 to output (0 if swapping token1 for token0)
     * @param amount1Out Amount of token1 to output (0 if swapping token0 for token1)
     * @param to Address to receive the output tokens
     * @param data Optional calldata to pass to flash loan callback
     */
    function swap(
        uint256 amount0Out,
        uint256 amount1Out,
        address to,
        bytes calldata data
    ) external override lock {
        if (amount0Out == 0 && amount1Out == 0)
            revert InsufficientOutputAmount();
        (uint112 _reserve0, uint112 _reserve1, ) = getReserves(); // gas savings
        if (amount0Out >= _reserve0 || amount1Out >= _reserve1) {
            revert InsufficientLiquidity();
        }

        uint256 balance0;
        uint256 balance1;
        {
            // scope for _token{0,1}, avoids stack too deep errors
            address _token0 = token0;
            address _token1 = token1;
            if (to == _token0 || to == _token1) revert InvalidTo();
            if (amount0Out > 0) _safeTransfer(_token0, to, amount0Out); // optimistically transfer tokens
            if (amount1Out > 0) _safeTransfer(_token1, to, amount1Out); // optimistically transfer tokens
            if (data.length > 0)
                ICallee(to).uniswapV2Call(
                    msg.sender,
                    amount0Out,
                    amount1Out,
                    data
                );
            balance0 = IERC20(_token0).balanceOf(address(this));
            balance1 = IERC20(_token1).balanceOf(address(this));
        }
        uint256 amount0In = balance0 > _reserve0 - amount0Out
            ? balance0 - (_reserve0 - amount0Out)
            : 0;
        uint256 amount1In = balance1 > _reserve1 - amount1Out
            ? balance1 - (_reserve1 - amount1Out)
            : 0;
        if (amount0In == 0 && amount1In == 0) revert InsufficientInputAmount();
        {
            // scope for reserve{0,1}Adjusted, avoids stack too deep errors
            uint256 balance0Adjusted = balance0 * 1000 - amount0In * 3;
            uint256 balance1Adjusted = balance1 * 1000 - amount1In * 3;
            if (
                balance0Adjusted * balance1Adjusted <
                uint256(_reserve0) * _reserve1 * 1e6
            ) {
                revert K();
            }
        }

        _update(balance0, balance1, _reserve0, _reserve1);
        emit Swap(msg.sender, amount0In, amount1In, amount0Out, amount1Out, to);
    }

    /**
     * @notice Force balances to match reserves by transferring excess tokens
     * @dev Used to recover tokens that were sent directly to the pair
     * @param to Address to receive the excess tokens
     */
    function skim(address to) external override lock {
        address _token0 = token0; // gas savings
        address _token1 = token1; // gas savings
        _safeTransfer(
            _token0,
            to,
            IERC20(_token0).balanceOf(address(this)) - reserve0
        );
        _safeTransfer(
            _token1,
            to,
            IERC20(_token1).balanceOf(address(this)) - reserve1
        );
    }

    /**
     * @notice Force reserves to match current token balances
     * @dev Used to sync reserves after direct token transfers to the pair
     */
    function sync() external override lock {
        _update(
            IERC20(token0).balanceOf(address(this)),
            IERC20(token1).balanceOf(address(this)),
            reserve0,
            reserve1
        );
    }
}

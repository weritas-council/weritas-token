// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts/access/Ownable.sol";

interface IVesting {
    function lockedAllocation(address user) external view returns (uint256);
}

interface IStaking {
    function stakedBalance(address user) external view returns (uint256);
}

interface IERC20Bal {
    function balanceOf(address user) external view returns (uint256);
}

contract WRTHGovernancePower is Ownable {

    IVesting  public vesting;
    IStaking  public staking;
    IERC20Bal public token;

    bool public includeWalletBalance = true;

    event VestingUpdated(address indexed newVesting);
    event StakingUpdated(address indexed newStaking);
    event TokenUpdated(address indexed newToken);
    event IncludeWalletBalanceChanged(bool status);

    constructor(
        address _owner,
        address _vesting,
        address _staking,
        address _token
    ) Ownable(_owner) {
        require(_owner   != address(0), "Invalid owner");
        require(_vesting != address(0), "Invalid vesting");

        vesting = IVesting(_vesting);
        staking = IStaking(_staking);
        token   = IERC20Bal(_token);
    }

    function setIncludeWalletBalance(bool _status) external onlyOwner {
        includeWalletBalance = _status;
        emit IncludeWalletBalanceChanged(_status);
    }

    function setVesting(address _vesting) external onlyOwner {
        require(_vesting != address(0), "Invalid vesting");
        vesting = IVesting(_vesting);
        emit VestingUpdated(_vesting);
    }

    function setStaking(address _staking) external onlyOwner {
        staking = IStaking(_staking);
        emit StakingUpdated(_staking);
    }

    function setToken(address _token) external onlyOwner {
        token = IERC20Bal(_token);
        emit TokenUpdated(_token);
    }

    function votingPower(address user) public view returns (uint256) {
        uint256 power = 0;

        power += vesting.lockedAllocation(user);

        if (address(staking) != address(0)) {
            power += staking.stakedBalance(user);
        }

        if (includeWalletBalance && address(token) != address(0)) {
            power += token.balanceOf(user);
        }

        return power;
    }

    function getVotes(address user) external view returns (uint256) {
        return votingPower(user);
    }

    function votingPowerBreakdown(address user)
        external
        view
        returns (uint256 fromVesting, uint256 fromStaking, uint256 fromWallet, uint256 total)
    {
        fromVesting = vesting.lockedAllocation(user);

        fromStaking = address(staking) != address(0)
            ? staking.stakedBalance(user)
            : 0;

        fromWallet = (includeWalletBalance && address(token) != address(0))
            ? token.balanceOf(user)
            : 0;

        total = fromVesting + fromStaking + fromWallet;
    }
}

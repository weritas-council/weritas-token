// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Votes.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

contract WeritasToken is ERC20, ERC20Permit, ERC20Votes, Pausable, Ownable {

    uint256 public constant MAX_SUPPLY = 10_000_000_000 * 10 ** 18;

    uint256 public immutable launchTime;
    uint256 public constant LOCK_DURATION = 180 days;

    mapping(address => bool) public isWhitelisted;
    bool public whitelistDisabled;

    event Whitelisted(address indexed account, bool status);
    event WhitelistDisabled();

    constructor(
        address councilStewardship,
        address networkIncentives,
        address acquisitionVault,
        address coreContributors,
        address techInfrastructure,
        address liquidityManager,
        address rewardDistributor
    )
        ERC20("Weritas", "WRTH")
        ERC20Permit("Weritas")
        Ownable(councilStewardship)
    {
        require(councilStewardship != address(0), "Invalid council");
        require(networkIncentives != address(0), "Invalid incentives");
        require(acquisitionVault != address(0), "Invalid acquisition vault");
        require(coreContributors != address(0), "Invalid core contributors");
        require(techInfrastructure != address(0), "Invalid infra");
        require(liquidityManager != address(0), "Invalid liquidity");
        require(rewardDistributor != address(0), "Invalid distributor");

        launchTime = block.timestamp;

        _mintChecked(councilStewardship,  2_000_000_000 * 10 ** 18);
        _mintChecked(networkIncentives,   2_500_000_000 * 10 ** 18);
        _mintChecked(acquisitionVault,    1_500_000_000 * 10 ** 18);
        _mintChecked(coreContributors,    1_500_000_000 * 10 ** 18);
        _mintChecked(techInfrastructure,  1_500_000_000 * 10 ** 18);
        _mintChecked(liquidityManager,    1_000_000_000 * 10 ** 18);

        _setWhitelist(acquisitionVault, true);
        _setWhitelist(rewardDistributor, true);

        _pause();
    }

    // ─────────────────────────────────────────
    // 🔒 SUPPLY CONTROL
    // ─────────────────────────────────────────

    function _mintChecked(address to, uint256 amount) internal {
        require(totalSupply() + amount <= MAX_SUPPLY, "Max supply exceeded");
        _mint(to, amount);
    }

    // ─────────────────────────────────────────
    // ⏱️ TIMELOCKED UNPAUSE
    // ─────────────────────────────────────────

    function unpause() external onlyOwner {
        require(block.timestamp >= launchTime + LOCK_DURATION, "Token locked");
        _unpause();
    }

    // ─────────────────────────────────────────
    // 🧾 WHITELIST MANAGEMENT
    // ─────────────────────────────────────────

    function addToWhitelist(address account) external onlyOwner {
        require(!whitelistDisabled, "Whitelist disabled");
        _setWhitelist(account, true);
    }

    function removeFromWhitelist(address account) external onlyOwner {
        require(!whitelistDisabled, "Whitelist disabled");
        _setWhitelist(account, false);
    }

    function disableWhitelist() external onlyOwner {
        whitelistDisabled = true;
        emit WhitelistDisabled();
    }

    function _setWhitelist(address account, bool status) internal {
        isWhitelisted[account] = status;
        emit Whitelisted(account, status);
    }

    // ─────────────────────────────────────────
    // 🔁 TRANSFER LOGIC
    // ─────────────────────────────────────────

    function _update(address from, address to, uint256 value)
        internal
        override(ERC20, ERC20Votes)
    {
        if (from != address(0) && paused()) {
            require(isWhitelisted[from], "Transfers paused");
        }

        super._update(from, to, value);
    }

    // ─────────────────────────────────────────
    // REQUIRED OVERRIDES
    // ─────────────────────────────────────────

    function nonces(address owner)
        public
        view
        override(ERC20Permit, Nonces)
        returns (uint256)
    {
        return super.nonces(owner);
    }
}
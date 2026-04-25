pragma solidity ^0.8.28;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

interface IAllocationDestination {
    function allocateFor(address user, uint256 amount) external;
}

interface IWeritasStaking {
    function stakeFor(address user, uint256 amount) external;
}

contract WeritasVesting is IAllocationDestination, Ownable {
    using SafeERC20 for IERC20;

    uint256 public constant VESTING_MONTHS = 36;

    uint256 public constant MONTH_DURATION = 30 days;

    IERC20  public immutable wrthToken;

    uint256 public immutable vestingStart;

    uint256 public immutable cliff;

    uint256 public immutable vestingDuration;

    mapping(address => uint256) public allocations;

    mapping(address => uint256) public released;

    uint256 public totalAllocated;

    address public authorizedSale;

    IWeritasStaking public stakingContract;

    event BeneficiaryAdded(address indexed beneficiary, uint256 amount);
    event BeneficiaryRemoved(address indexed beneficiary, uint256 forfeited);
    event TokensAutoStaked(address indexed beneficiary, uint256 amount);
    event AuthorizedSaleSet(address indexed sale);
    event StakingContractSet(address indexed stakingContract);

    modifier onlyAuthorized() {
        require(
            msg.sender == owner() || msg.sender == authorizedSale,
            "WeritasVesting: not authorized"
        );
        _;
    }

    constructor(
        address _wrth,
        address _owner,
        uint256 _vestingStart
    ) Ownable(_owner) {
        require(_wrth  != address(0), "WeritasVesting: invalid token");
        require(_owner != address(0), "WeritasVesting: invalid owner");
        require(_vestingStart > 0,    "WeritasVesting: invalid start");

        wrthToken       = IERC20(_wrth);
        vestingStart    = _vestingStart;
        cliff           = _vestingStart + 365 days;
        vestingDuration = VESTING_MONTHS * MONTH_DURATION;
    }

    function setAuthorizedSale(address _sale) external onlyOwner {
        require(_sale != address(0), "WeritasVesting: invalid sale address");
        authorizedSale = _sale;
        emit AuthorizedSaleSet(_sale);
    }

    function setStakingContract(address _staking) external onlyOwner {
        require(_staking != address(0), "WeritasVesting: invalid staking address");
        stakingContract = IWeritasStaking(_staking);
        emit StakingContractSet(_staking);
    }

    function _allocate(address user, uint256 amount) internal {
        require(user   != address(0), "WeritasVesting: invalid address");
        require(amount > 0,           "WeritasVesting: amount must be > 0");

        uint256 existing = allocations[user];
        uint256 newTotal = totalAllocated - existing + amount;

        require(
            newTotal <= wrthToken.balanceOf(address(this)),
            "WeritasVesting: allocations exceed contract balance"
        );

        totalAllocated    = newTotal;
        allocations[user] = amount;

        emit BeneficiaryAdded(user, amount);
    }

    function allocateFor(address user, uint256 amount) external override onlyAuthorized {
        _allocate(user, amount);
    }

    function addBeneficiary(address beneficiary, uint256 amount) external onlyOwner {
        _allocate(beneficiary, amount);
    }

    function removeBeneficiary(address beneficiary) external onlyOwner {
        require(allocations[beneficiary] > 0, "WeritasVesting: not a beneficiary");

        uint256 current  = allocations[beneficiary];
        uint256 rel      = released[beneficiary];
        uint256 unvested = current > rel ? current - rel : 0;

        totalAllocated           -= current;
        allocations[beneficiary]  = 0;

        emit BeneficiaryRemoved(beneficiary, unvested);
    }

    function stakeFor(address user, uint256 amount) external onlyAuthorized {
        _allocate(user, amount);
    }

    function lockedAllocation(address beneficiary) external view returns (uint256) {
        uint256 alloc = allocations[beneficiary];
        uint256 rel   = released[beneficiary];
        if (alloc <= rel) return 0;
        return alloc - rel;
    }

    function getReleasable(address beneficiary) public view returns (uint256) {
        uint256 vested = vestedAmount(beneficiary, block.timestamp);
        uint256 alreadyReleased = released[beneficiary];
        if (vested <= alreadyReleased) return 0;
        return vested - alreadyReleased;
    }

    function vestedAmount(address beneficiary, uint256 timestamp)
        public
        view
        returns (uint256)
    {
        uint256 alloc = allocations[beneficiary];
        if (alloc == 0 || timestamp < cliff) return 0;

        uint256 monthsElapsed = (timestamp - cliff) / MONTH_DURATION;
        if (monthsElapsed >= VESTING_MONTHS) return alloc;

        return (alloc * monthsElapsed) / VESTING_MONTHS;
    }

    function vestedAmount(address beneficiary) external view returns (uint256) {
        return vestedAmount(beneficiary, block.timestamp);
    }

    function cliffEnd() external view returns (uint256) {
        return cliff;
    }

    function vestingEnd() external view returns (uint256) {
        return cliff + vestingDuration;
    }

    function release() external {
        require(allocations[msg.sender] > 0, "WeritasVesting: not a beneficiary");
        require(address(stakingContract) != address(0), "WeritasVesting: staking contract not set");

        uint256 releasable = getReleasable(msg.sender);
        require(releasable > 0, "WeritasVesting: nothing to release");

        released[msg.sender] += releasable;

        wrthToken.safeIncreaseAllowance(address(stakingContract), releasable);
        stakingContract.stakeFor(msg.sender, releasable);

        emit TokensAutoStaked(msg.sender, releasable);
    }

    function recoverToken(address tokenAddress, uint256 amount) external onlyOwner {
        require(tokenAddress != address(wrthToken), "WeritasVesting: cannot recover WRTH");
        IERC20(tokenAddress).safeTransfer(owner(), amount);
    }
}

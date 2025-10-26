
// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.24;

import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { AccessControl } from "@openzeppelin/contracts/access/AccessControl.sol";
import { Pausable } from "@openzeppelin/contracts/utils/Pausable.sol";
import { SoulboundProofToken } from "./SoulBoundProofToken.sol";

/**
 * @title RemitLendLendingPool
 * @notice Decentralized lending pool for verified income holders
 */
contract RemitLendLendingPool is ReentrancyGuard, AccessControl, Pausable {
    bytes32 public constant OPERATOR_ROLE = keccak256("OPERATOR_ROLE");
    
    SoulboundProofToken public proofToken;
    
    struct Loan {
        address borrower;
        uint256 amount;
        uint256 interestRate; // basis points (e.g., 500 = 5%)
        uint256 duration;
        uint256 startTime;
        uint256 repaidAmount;
        bool isActive;
        bool isRepaid;
    }
    
    struct LendingPool {
        uint256 totalDeposits;
        uint256 totalLoaned;
        uint256 interestAccrued;
    }
    
    mapping(uint256 => Loan) public loans;
    mapping(address => uint256[]) public userLoans;
    mapping(address => uint256) public deposits;
    
    LendingPool public pool;
    uint256 public loanIdCounter;
    
    uint256 public constant MAX_LTV = 5000; // 50% LTV ratio
    uint256 public constant BASIS_POINTS = 10000;
    uint256 public protocolFee = 200; // 2%
    
    event Deposited(address indexed lender, uint256 amount);
    event Withdrawn(address indexed lender, uint256 amount);
    event LoanRequested(
        uint256 indexed loanId,
        address indexed borrower,
        uint256 amount
    );
    event LoanRepaid(uint256 indexed loanId, uint256 amount);
    
    error InsufficientLiquidity();
    error InsufficientVerifiedIncome();
    error LoanNotActive();
    
    constructor(address _proofToken) {
        proofToken = SoulboundProofToken(_proofToken);
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(OPERATOR_ROLE, msg.sender);
    }
    
    function deposit() external payable nonReentrant whenNotPaused {
        require(msg.value > 0, "Must deposit more than 0");
        
        deposits[msg.sender] += msg.value;
        pool.totalDeposits += msg.value;
        
        emit Deposited(msg.sender, msg.value);
    }
    
    function withdraw(uint256 amount) external nonReentrant whenNotPaused {
        require(deposits[msg.sender] >= amount, "Insufficient balance");
        require(
            address(this).balance >= amount,
            "Insufficient pool liquidity"
        );
        
        deposits[msg.sender] -= amount;
        pool.totalDeposits -= amount;
        
        payable(msg.sender).transfer(amount);
        
        emit Withdrawn(msg.sender, amount);
    }
    
    function requestLoan(
        uint256 amount,
        uint256 duration
    ) external nonReentrant whenNotPaused returns (uint256) {
        uint256 verifiedIncome = proofToken.getTotalVerifiedIncome(msg.sender);
        
        if (verifiedIncome == 0) revert InsufficientVerifiedIncome();
        
        uint256 maxLoanAmount = (verifiedIncome * MAX_LTV) / BASIS_POINTS;
        require(amount <= maxLoanAmount, "Exceeds maximum loan amount");
        
        if (address(this).balance < amount) revert InsufficientLiquidity();
        
        uint256 loanId = loanIdCounter++;
        uint256 interestRate = calculateInterestRate(msg.sender, amount);
        
        loans[loanId] = Loan({
            borrower: msg.sender,
            amount: amount,
            interestRate: interestRate,
            duration: duration,
            startTime: block.timestamp,
            repaidAmount: 0,
            isActive: true,
            isRepaid: false
        });
        
        userLoans[msg.sender].push(loanId);
        pool.totalLoaned += amount;
        
        payable(msg.sender).transfer(amount);
        
        emit LoanRequested(loanId, msg.sender, amount);
        
        return loanId;
    }
    
    function repayLoan(uint256 loanId) external payable nonReentrant {
        Loan storage loan = loans[loanId];
        
        if (!loan.isActive) revert LoanNotActive();
        require(loan.borrower == msg.sender, "Not loan borrower");
        
        uint256 totalOwed = calculateTotalOwed(loanId);
        require(msg.value >= totalOwed - loan.repaidAmount, "Insufficient payment");
        
        loan.repaidAmount += msg.value;
        
        if (loan.repaidAmount >= totalOwed) {
            loan.isActive = false;
            loan.isRepaid = true;
            pool.totalLoaned -= loan.amount;
            
            uint256 protocolFeeAmount = (msg.value * protocolFee) / BASIS_POINTS;
            uint256 interestToPool = msg.value - protocolFeeAmount;
            pool.interestAccrued += interestToPool;
        }
        
        emit LoanRepaid(loanId, msg.value);
    }
    
    function calculateInterestRate(address borrower, uint256 amount) 
        public 
        view 
        returns (uint256) 
    {
        uint256 verifiedIncome = proofToken.getTotalVerifiedIncome(borrower);
        uint256 utilizationRate = (amount * BASIS_POINTS) / verifiedIncome;
        
        // Base rate 5% + utilization adjustment
        uint256 baseRate = 500;
        uint256 adjustedRate = baseRate + (utilizationRate / 10);
        
        return adjustedRate > 2000 ? 2000 : adjustedRate; // Cap at 20%
    }
    
    function calculateTotalOwed(uint256 loanId) public view returns (uint256) {
        Loan memory loan = loans[loanId];
        
        uint256 timeElapsed = block.timestamp - loan.startTime;
        uint256 interest = (loan.amount * loan.interestRate * timeElapsed) / 
                          (BASIS_POINTS * 365 days);
        
        return loan.amount + interest;
    }
    
    function getUserLoans(address user) external view returns (uint256[] memory) {
        return userLoans[user];
    }
    
    function getPoolStats() external view returns (
        uint256 totalDeposits_,
        uint256 totalLoaned_,
        uint256 interestAccrued_,
        uint256 availableLiquidity
    ) {
        return (
            pool.totalDeposits,
            pool.totalLoaned,
            pool.interestAccrued,
            address(this).balance
        );
    }
    
    function pause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }
    
    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }
    
    receive() external payable {}
}

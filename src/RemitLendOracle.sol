// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.20;

import { AccessControl } from "@openzeppelin/contracts/access/AccessControl.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title RemitLendOracle
 * @notice Chainlink-based oracle for income verification
 */
contract RemitLendOracle is AccessControl, ReentrancyGuard {
    bytes32 public constant VALIDATOR_ROLE = keccak256("VALIDATOR_ROLE");
    
    struct VerificationRequest {
        address user;
        bytes32 dataHash;
        uint256 amount;
        uint256 timestamp;
        bool verified;
        uint256 validatorCount;
    }
    
    mapping(bytes32 => VerificationRequest) public requests;
    mapping(bytes32 => mapping(address => bool)) public validatorVotes;
    
    uint256 public requiredValidators = 2;
    uint256 public verificationFee = 0.001 ether;
    
    event VerificationRequested(
        bytes32 indexed requestId,
        address indexed user,
        uint256 amount
    );
    
    event VerificationConfirmed(
        bytes32 indexed requestId,
        address indexed validator
    );
    
    event VerificationCompleted(bytes32 indexed requestId);
    
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
    }
    
    function requestVerification(
        address user,
        bytes32 dataHash,
        uint256 amount
    ) external payable returns (bytes32) {
        require(msg.value >= verificationFee, "Insufficient fee");
        
        // bytes32 requestId = keccak256(
        //     abi.encodePacked(user, dataHash, amount, block.timestamp)
        // );

        bytes32 requestId;
        assembly {
            let ptr := mload(0x40)
            mstore(ptr, user)
            mstore(add(ptr, 0x20), dataHash)
            mstore(add(ptr, 0x40), amount)
            mstore(add(ptr, 0x60), timestamp())
            requestId := keccak256(ptr, 0x80)
        }
        
        requests[requestId] = VerificationRequest({
            user: user,
            dataHash: dataHash,
            amount: amount,
            timestamp: block.timestamp,
            verified: false,
            validatorCount: 0
        });
        
        emit VerificationRequested(requestId, user, amount);
        
        return requestId;
    }
    
    function confirmVerification(bytes32 requestId) 
        external 
        onlyRole(VALIDATOR_ROLE) 
    {
        VerificationRequest storage request = requests[requestId];
        require(request.timestamp > 0, "Request does not exist");
        require(!request.verified, "Already verified");
        require(!validatorVotes[requestId][msg.sender], "Already voted");
        
        validatorVotes[requestId][msg.sender] = true;
        request.validatorCount++;
        
        emit VerificationConfirmed(requestId, msg.sender);
        
        if (request.validatorCount >= requiredValidators) {
            request.verified = true;
            emit VerificationCompleted(requestId);
        }
    }
    
    function getVerificationStatus(bytes32 requestId) 
        external 
        view 
        returns (bool) 
    {
        return requests[requestId].verified;
    }
    
    function setRequiredValidators(uint256 _required) 
        external 
        onlyRole(DEFAULT_ADMIN_ROLE) 
    {
        require(_required > 0, "Must require at least 1 validator");
        requiredValidators = _required;
    }
    
    function setVerificationFee(uint256 _fee) 
        external 
        onlyRole(DEFAULT_ADMIN_ROLE) 
    {
        verificationFee = _fee;
    }
    
    function withdrawFees() external onlyRole(DEFAULT_ADMIN_ROLE) {
        payable(msg.sender).transfer(address(this).balance);
    }
}

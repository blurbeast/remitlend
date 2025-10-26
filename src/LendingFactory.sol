

// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.24;

import { AccessControl } from "@openzeppelin/contracts/access/AccessControl.sol";
import { SoulboundProofToken } from "./SoulBoundProofToken.sol";
import { RemitLendOracle } from "./RemitLendOracle.sol";
import { RemitLendLendingPool } from "./LendingPool.sol";

/**
 * @title RemitLendFactory
 * @notice Factory contract for deploying RemitLend instances
 */
contract RemitLendFactory is AccessControl {
    bytes32 public constant DEPLOYER_ROLE = keccak256("DEPLOYER_ROLE");
    
    address[] public deployedProofTokens;
    address[] public deployedOracles;
    address[] public deployedPools;
    
    event RemitLendDeployed(
        address indexed proofToken,
        address indexed oracle,
        address indexed pool
    );
    
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(DEPLOYER_ROLE, msg.sender);
    }
    
    function deployRemitLend() external onlyRole(DEPLOYER_ROLE) returns (
        address proofToken,
        address oracle,
        address pool
    ) {
        SoulboundProofToken newProofToken = new SoulboundProofToken();
        RemitLendOracle newOracle = new RemitLendOracle();
        RemitLendLendingPool newPool = new RemitLendLendingPool(address(newProofToken));
        
        newProofToken.grantRole(newProofToken.MINTER_ROLE(), address(newOracle));
        
        deployedProofTokens.push(address(newProofToken));
        deployedOracles.push(address(newOracle));
        deployedPools.push(address(newPool));
        
        emit RemitLendDeployed(
            address(newProofToken),
            address(newOracle),
            address(newPool)
        );
        
        return (address(newProofToken), address(newOracle), address(newPool));
    }
    
    function getDeployments() external view returns (
        address[] memory,
        address[] memory,
        address[] memory
    ) {
        return (deployedProofTokens, deployedOracles, deployedPools);
    }
}
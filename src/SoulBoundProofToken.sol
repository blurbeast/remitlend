// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity 0.8.24;

import { ERC721 } from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import { AccessControl } from "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { Pausable } from "@openzeppelin/contracts/utils/Pausable.sol";

/**
 * @title IRemitLendOracle
 * @notice Interface for oracle verification services
 */
interface IRemitLendOracle {
    function verifyIncome(
        address user,
        bytes32 dataHash,
        uint256 amount,
        bytes calldata signature
    ) external returns (bool);
    
    function getVerificationStatus(bytes32 requestId) external view returns (bool);
}

/**
 * @title SoulboundProofToken
 * @notice Non-transferable proof token representing verified income
 */
contract SoulboundProofToken is ERC721, AccessControl, Pausable {
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 public constant VERIFIER_ROLE = keccak256("VERIFIER_ROLE");
    
    uint256 private _tokenIdCounter;
    
    struct IncomeProof {
        address owner;
        uint256 verifiedAmount;
        uint256 verificationDate;
        bytes32 dataHash;
        string dataSource; // western_union, api, etc
        bool isActive;
        uint256 expiryDate;
    }
    
    mapping(uint256 => IncomeProof) public proofs;
    mapping(address => uint256[]) public userProofs;
    mapping(bytes32 => bool) public usedDataHashes;
    
    event ProofMinted(
        uint256 indexed tokenId,
        address indexed owner,
        uint256 amount,
        bytes32 dataHash
    );
    
    event ProofRevoked(uint256 indexed tokenId, string reason);
    
    error SoulboundTokenTransferNotAllowed();
    error ProofExpired();
    error DataHashAlreadyUsed();
    
    constructor() ERC721("RemitLend Proof Token", "RLPT") {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(MINTER_ROLE, msg.sender);
    }
    
    function mint(
        address to,
        uint256 verifiedAmount,
        bytes32 dataHash,
        string memory dataSource,
        uint256 validityPeriod
    ) external onlyRole(MINTER_ROLE) whenNotPaused returns (uint256) {
        if (usedDataHashes[dataHash]) revert DataHashAlreadyUsed();
        
        uint256 tokenId = _tokenIdCounter++;
        _safeMint(to, tokenId);
        
        proofs[tokenId] = IncomeProof({
            owner: to,
            verifiedAmount: verifiedAmount,
            verificationDate: block.timestamp,
            dataHash: dataHash,
            dataSource: dataSource,
            isActive: true,
            expiryDate: block.timestamp + validityPeriod
        });
        
        userProofs[to].push(tokenId);
        usedDataHashes[dataHash] = true;
        
        emit ProofMinted(tokenId, to, verifiedAmount, dataHash);
        
        return tokenId;
    }
    
    function revokeProof(uint256 tokenId, string memory reason) 
        external 
        onlyRole(VERIFIER_ROLE) 
    {
        // require(_exists(tokenId), "Token does not exist");
        proofs[tokenId].isActive = false;
        emit ProofRevoked(tokenId, reason);
    }
    
    function getUserProofs(address user) external view returns (uint256[] memory) {
        return userProofs[user];
    }
    
    function getActiveProofs(address user) external view returns (uint256[] memory) {
        uint256[] memory allProofs = userProofs[user];
        uint256 activeCount = 0;
        
        for (uint256 i = 0; i < allProofs.length; i++) {
            if (proofs[allProofs[i]].isActive && 
                proofs[allProofs[i]].expiryDate > block.timestamp) {
                activeCount++;
            }
        }
        
        uint256[] memory activeProofs = new uint256[](activeCount);
        uint256 index = 0;
        
        for (uint256 i = 0; i < allProofs.length; i++) {
            if (proofs[allProofs[i]].isActive && 
                proofs[allProofs[i]].expiryDate > block.timestamp) {
                activeProofs[index++] = allProofs[i];
            }
        }
        
        return activeProofs;
    }
    
    function getTotalVerifiedIncome(address user) external view returns (uint256) {
        uint256[] memory allProofs = userProofs[user];
        uint256 total = 0;
        
        for (uint256 i = 0; i < allProofs.length; i++) {
            IncomeProof memory proof = proofs[allProofs[i]];
            if (proof.isActive && proof.expiryDate > block.timestamp) {
                total += proof.verifiedAmount;
            }
        }
        
        return total;
    }
    
    // Soulbound: Override transfer functions
    function _transfer(address, address, uint256) internal pure override {
        revert SoulboundTokenTransferNotAllowed();
    }
    
    function approve(address, uint256) public pure override {
        revert SoulboundTokenTransferNotAllowed();
    }
    
    function setApprovalForAll(address, bool) public pure override {
        revert SoulboundTokenTransferNotAllowed();
    }
    
    function pause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }
    
    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }
    
    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721, AccessControl)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}

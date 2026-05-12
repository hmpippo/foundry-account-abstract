// SPDX-License-Identifier: MIT

pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";
import {ZkMinimalAccount} from "src/zksync/ZkMinimalAccount.sol";
import {
    Transaction
} from "lib/foundry-era-contracts/src/system-contracts/contracts/libraries/MemoryTransactionHelper.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";
import {
    MemoryTransactionHelper
} from "lib/foundry-era-contracts/src/system-contracts/contracts/libraries/MemoryTransactionHelper.sol";
import {BOOTLOADER_FORMAL_ADDRESS} from "lib/foundry-era-contracts/src/system-contracts/contracts/Constants.sol";
import {
    IAccount,
    ACCOUNT_VALIDATION_SUCCESS_MAGIC
} from "lib/foundry-era-contracts/src/system-contracts/contracts/interfaces/IAccount.sol";

contract ZkMinimalAccountTest is Test {
    using MessageHashUtils for bytes32;

    ZkMinimalAccount minimalAccount;
    ERC20Mock usdc;
    uint256 constant AMOUNT = 1e18;
    bytes32 constant EMPTY_BYTES32 = bytes32(0);
    address constant ANVIL_DEFAULT_ACCOUNT = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
    uint256 constant ANVIL_DEFAULT_KEY = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;

    function setUp() public {
        minimalAccount = new ZkMinimalAccount();
        minimalAccount.transferOwnership(ANVIL_DEFAULT_ACCOUNT);
        usdc = new ERC20Mock();
        vm.deal(address(minimalAccount), AMOUNT);
    }

    function testZkOwnerCanExecuteCommands() public {
        // Arrange
        address dest = address(usdc);
        uint256 value = 0;
        bytes memory functionData = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);
        Transaction memory transaction = _createUnsignedTransaction(
            minimalAccount.owner(), // 'from' is the owner of the smart account
            113, // Transaction type for zkSync AA (0x71)
            dest, // 'to' is the USDC contract address
            value, // 'value' is 0 for this mint call
            functionData // 'data' is the encoded mint function call
        );

        // Act
        vm.prank(minimalAccount.owner());
        minimalAccount.executeTransaction(EMPTY_BYTES32, EMPTY_BYTES32, transaction);

        // Assert
        assertEq(usdc.balanceOf(address(minimalAccount)), AMOUNT, "USDC balance should increase");
    }

    function testZkValidateTransaction() public {
        // Arrange
        address dest = address(usdc);
        uint256 value = 0;
        bytes memory functionData = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);
        // Create an unsigned zkSync Era transaction (type 113)
        // The _createUnsignedTransaction helper is assumed to be similar to previous lessons,
        // populating fields like nonce, from, to, gasLimit, gasPerPubdataByteLimit, etc.
        // For this lesson, `minimalAccount.owner()` is ANVIL_DEFAULT_ACCOUNT due to setUp.
        // The nonce should be the current expected nonce for the account.
        Transaction memory transaction =
            _createUnsignedTransaction(minimalAccount.owner(), 113, dest, value, functionData);
        // Sign the transaction using a new helper
        transaction = _signTransaction(transaction);

        // Act
        // Simulate the call originating from the Bootloader
        vm.prank(BOOTLOADER_FORMAL_ADDRESS);
        // The first two arguments (_txHash, _suggestedSignedHash) are passed as EMPTY_BYTES32
        // as they are not central to this basic signature validation test.
        bytes4 magic = minimalAccount.validateTransaction(EMPTY_BYTES32, EMPTY_BYTES32, transaction);

        // Assert
        assertEq(magic, ACCOUNT_VALIDATION_SUCCESS_MAGIC, "Validation did not return success magic");
    }

    /*//////////////////////////////////////////////////////////////
                                HELPERS
    //////////////////////////////////////////////////////////////*/

    function _createUnsignedTransaction(
        address from,
        uint8 transactionType,
        address to,
        uint256 value,
        bytes memory functionData
    ) internal view returns (Transaction memory) {
        uint256 nonce = vm.getNonce(address(minimalAccount));
        bytes32[] memory factoryDeps = new bytes32[](0);

        return Transaction({
            txType: transactionType, // e.g., 113 for zkSync AA
            from: uint256(uint160(from)), // Cast 'from' address to uint256
            to: uint256(uint160(to)), // Cast 'to' address to uint256
            gasLimit: 16777216, // Placeholder value (adjust as needed)
            gasPerPubdataByteLimit: 16777216, // Placeholder value
            maxFeePerGas: 16777216, // Placeholder value
            maxPriorityFeePerGas: 16777216, // Placeholder value
            paymaster: 0, // No paymaster for this example
            nonce: nonce, // Use the fetched nonce
            value: value, // Value to be transferred
            reserved: [uint256(0), uint256(0), uint256(0), uint256(0)], // Default empty
            data: functionData, // Transaction calldata
            signature: hex"", // Empty signature for an unsigned transaction
            factoryDeps: factoryDeps, // Empty factory dependencies
            paymasterInput: hex"", // No paymaster input
            reservedDynamic: hex"" // Empty reserved dynamic field
        });
    }

    function _signTransaction(Transaction memory transaction) internal view returns (Transaction memory) {
        // 1. Encode the transaction hash for signing
        // MemoryTransactionHelper.encodeHash is specific to zkSync transaction structures
        bytes32 unsignedTransactionHash = MemoryTransactionHelper.encodeHash(transaction);
        // 2. Convert to Ethereum standard signed message hash format
        // This ensures compatibility with vm.sign, which expects an EIP-191 prefixed hash.
        bytes32 digest = unsignedTransactionHash.toEthSignedMessageHash();
        // 3. Sign the digest using vm.sign and the known private key
        uint8 v;
        bytes32 r;
        bytes32 s;
        (v, r, s) = vm.sign(ANVIL_DEFAULT_KEY, digest);
        // 4. Create a mutable copy of the transaction to add the signature
        Transaction memory signedTransaction = transaction;
        // 5. Pack the signature components (r, s, v) into the signature field
        // The order r, s, v is a common convention.
        signedTransaction.signature = abi.encodePacked(r, s, v);
        return signedTransaction;
    }
}

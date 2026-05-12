// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Script, console} from "forge-std/Script.sol";
import {PackedUserOperation} from "lib/account-abstraction/contracts/interfaces/PackedUserOperation.sol";
import {HelperConfig} from "script/HelperConfig.s.sol";
import {IEntryPoint} from "lib/account-abstraction/contracts/interfaces/IEntryPoint.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

contract SendPackedUserOp is Script {
    using MessageHashUtils for bytes32;

    uint256 ANVIL_DEFAULT_PRIVATE_KEY = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80; // Default Anvil key 0

    function run() public {}

    function generateSignedUserOperation(
        bytes memory callData,
        HelperConfig.NetworkConfig memory config,
        address minimalAccount
    ) public view returns (PackedUserOperation memory) {
        // Step 1: Generate the unsigned UserOperation data
        uint256 nonce = IEntryPoint(config.entryPoint).getNonce(minimalAccount, 0);
        PackedUserOperation memory userOp = _generateUnsignedUserOperation(callData, minimalAccount, nonce);

        // Step 2: Get the userOpHash from the EntryPoint
        bytes32 userOpHash = IEntryPoint(config.entryPoint).getUserOpHash(userOp);
        // Prepare the hash for EIP-191 signing (standard Ethereum signed message)
        // This prepends "\x19Ethereum Signed Message:\n32" and re-hashes.
        bytes32 digest = userOpHash.toEthSignedMessageHash();
        // console.log("UserOperation Hash:", userOpHash);
        console.log("Digest for signing (EIP-191) in sendop script: ", uint256(digest));

        // Step 3: Sign the digest conditionally
        uint8 v;
        bytes32 r;
        bytes32 s;

        if (block.chainid == 31337) {
            // Anvil's default chain ID
            (v, r, s) = vm.sign(ANVIL_DEFAULT_PRIVATE_KEY, digest);
        } else {
            // For scripts or other networks where config.account is unlocked
            (v, r, s) = vm.sign(config.account, digest);
        }
        // Construct the final signature.
        // IMPORTANT: The order is R, S, V (abi.encodePacked(r, s, v)).
        // This differs from vm.sign's return order (v, r, s).
        userOp.signature = abi.encodePacked(r, s, v);

        return userOp;
    }

    function _generateUnsignedUserOperation(bytes memory callData, address sender, uint256 nonce)
        internal
        pure
        returns (PackedUserOperation memory)
    {
        // Placeholder gas values; these should be estimated or configured properly
        uint256 verificationGasLimit = 200000;
        uint256 callGasLimit = 300000;
        uint256 maxPriorityFeePerGas = 2 gwei;
        uint256 maxFeePerGas = 100 gwei;
        bytes32 accountGasLimits = bytes32((uint256(verificationGasLimit) << 128) | callGasLimit);
        bytes32 gasFees = bytes32((uint256(maxPriorityFeePerGas) << 128) | maxFeePerGas);

        return PackedUserOperation({
            sender: sender,
            nonce: nonce,
            initCode: hex"", // Empty for existing accounts
            callData: callData,
            accountGasLimits: accountGasLimits,
            preVerificationGas: verificationGasLimit + 50000, // Often related to verificationGasLimit
            gasFees: gasFees,
            paymasterAndData: hex"", // Empty if not using a paymaster
            signature: hex"" // Crucially, the signature is blank for an unsigned operation
        });
    }
}

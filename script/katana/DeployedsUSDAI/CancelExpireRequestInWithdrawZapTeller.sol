// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.21;

import "forge-std/Script.sol";
import {ERC20} from "@solmate/tokens/ERC20.sol";
import {BoringVault} from "src/base/BoringVault.sol";
import {KatanaAddresses} from "test/resources/KatanaAddresses.sol";
import {AtomicQueue, AtomicRequest} from "src/atomic-queue/AtomicQueue.sol";
import {Deployer} from "src/helper/Deployer.sol";
import {ContractNames} from "resources/ContractNames.sol";
import {MerkleTreeHelper} from "test/resources/MerkleTreeHelper/MerkleTreeHelper.sol";
import {WithdrawZapTeller, ZapAtomicRequest} from "src/zaps/WithdrawZapTeller.sol";

contract USDAICancelExpireRequestInWithdrawZapTellerScript is Script, KatanaAddresses, ContractNames, MerkleTreeHelper {
    // Contract instances
    Deployer public deployer;
    BoringVault boringVault;
    AtomicQueue queue;
    WithdrawZapTeller public withdrawZapTeller;

    function setUp() public {
        vm.createSelectFork("katana");
        setSourceChainName("katana");
        deployer = Deployer(getAddress(sourceChain, "deployerAddress"));

        boringVault = BoringVault(payable(previoussuperUSD));
        queue = AtomicQueue(deployer.getAddress(UsdaiVaultQueueName));
        withdrawZapTeller = WithdrawZapTeller(0x5E305dcB433D80519Ce2B5cb0f6A05Edb42776d2);
    }

    function run() public {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address signer = vm.addr(privateKey);
        console.log("signer:", signer);
        console.log("WithdrawZapTeller:", address(withdrawZapTeller));

        ERC20 sSuperUSD = ERC20(withdrawZapTeller.sSuperUSD());

        (bytes32[] memory requestIds, ZapAtomicRequest[] memory requests) =
            withdrawZapTeller.getExistingZapWithdrawRequests();

        console.log("Current block.timestamp:", block.timestamp);
        console.log("existing request count:", requestIds.length);

        uint256 expiredCount;
        for (uint256 i = 0; i < requests.length; i++) {
            if (_isExpired(requests[i])) {
                expiredCount++;
                console.log("expired requestId:", vm.toString(requestIds[i]));
                console.log("  sender:", requests[i].sender);
                console.log("  deadline:", requests[i].deadline);
            }
        }
        console.log("expired count:", expiredCount);
        if (expiredCount == 0) return;

        ZapAtomicRequest[] memory expiredRequests = new ZapAtomicRequest[](expiredCount);
        uint256[] memory balancesBefore = new uint256[](expiredCount);
        uint256 idx;
        for (uint256 i = 0; i < requests.length; i++) {
            if (_isExpired(requests[i])) {
                expiredRequests[idx] = requests[i];
                address sender = requests[i].sender;
                balancesBefore[idx] = sSuperUSD.balanceOf(sender);
                console.log("sender sSuperUSD balance before:", sender, balancesBefore[idx]);
                ++idx;
            }
        }

        vm.startBroadcast(privateKey);
        withdrawZapTeller.cancelZapAtomicRequestByAdmin(expiredRequests);
        vm.stopBroadcast();

        for (uint256 i = 0; i < expiredRequests.length; i++) {
            address sender = expiredRequests[i].sender;
            uint256 balanceAfter = sSuperUSD.balanceOf(sender);
            console.log("sender sSuperUSD balance after:", sender, balanceAfter);
            require(balanceAfter > balancesBefore[i], "sender sSuperUSD balance not restored after cancel");
        }
        console.log("cancelZapAtomicRequestByAdmin done for", expiredCount, "expired requests");
    }

    function _isExpired(ZapAtomicRequest memory request) internal view returns (bool) {
        return block.timestamp > request.deadline && request.offerAmount != 1;
    }
}

// SPDX-License-Identifier: Apache-2.0
// Dry run only (omit --broadcast):
// source .env
// FOUNDRY_EVM_VERSION=cancun forge script script/plume/DeployedsUSDAI/AdminWithdraw.s.sol:sUSDAIAdminWithdrawScript --skip test -vv
pragma solidity 0.8.21;

import "forge-std/Script.sol";
import {ERC20} from "@solmate/tokens/ERC20.sol";
import {BoringVault} from "src/base/BoringVault.sol";
import {TellerWithMultiAssetSupport} from "src/base/Roles/TellerWithMultiAssetSupport.sol";
import {ArcticArchitectureLens} from "src/helper/ArcticArchitectureLens.sol";
import {AccountantWithRateProviders} from "src/base/Roles/AccountantWithRateProviders.sol";
import {PlumeAddresses} from "test/resources/PlumeAddresses.sol";
import {Deployer} from "src/helper/Deployer.sol";
import {ContractNames} from "resources/ContractNames.sol";
import {MerkleTreeHelper} from "test/resources/MerkleTreeHelper/MerkleTreeHelper.sol";
import {FixedPointMathLib} from "@solmate/utils/FixedPointMathLib.sol";

contract sUSDAIAdminWithdrawScript is Script, PlumeAddresses, ContractNames, MerkleTreeHelper {
    using FixedPointMathLib for uint256;

    // Contract instances
    Deployer public deployer;
    BoringVault boringVault;
    TellerWithMultiAssetSupport teller;
    ArcticArchitectureLens lens;
    AccountantWithRateProviders accountant;

    address public constant HOLDER = 0xbf106996b98f59EbF82A2cc9660cF0E65Bc1a669;

    function setUp() public {
        vm.createSelectFork("plume");
        setSourceChainName("plume");
        deployer = Deployer(getAddress(sourceChain, "deployerAddress"));

        // Initialize contract instances
        boringVault = BoringVault(payable(previoussSuperUSD));
        teller = TellerWithMultiAssetSupport(deployer.getAddress(sUsdaiVaultTellerName));
        lens = ArcticArchitectureLens(deployer.getAddress(sUsdaiArcticArchitectureLensName));
        accountant = AccountantWithRateProviders(deployer.getAddress(sUsdaiVaultAccountantName));
    }

    function run() public {
        require(block.chainid == 98866, "Wrong chain");
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address admin = vm.addr(privateKey);
        require(
            admin == boringVault.owner()
                || boringVault.authority().canCall(admin, address(boringVault), BoringVault.exit.selector),
            "Admin cannot exit"
        );
        require(address(accountant.vault()) == address(boringVault), "Wrong accountant vault");
        require(address(accountant.base()) == address(USDAI), "Wrong base asset");

        uint256 withdrawShares = boringVault.balanceOf(HOLDER);
        require(withdrawShares > 0, "Holder has no shares");
        uint256 rate = accountant.getRateInQuoteSafe(USDAI);
        uint256 assetAmount = withdrawShares.mulDivDown(rate, 10 ** boringVault.decimals());
        require(assetAmount > 0, "Zero payout");
        uint256 assetsBefore = USDAI.balanceOf(HOLDER);
        uint256 vaultAssetsBefore = USDAI.balanceOf(address(boringVault));
        uint256 supplyBefore = boringVault.totalSupply();
        require(vaultAssetsBefore >= assetAmount, "Insufficient superUSD liquidity");

        console.log("Fork block", block.number);
        console.log("Admin", admin);
        console.log("Redeemed holder", HOLDER);
        console.log("Rate (raw)", rate);
        console.log("sSuperUSD burned (raw)", withdrawShares);
        console.log("superUSD paid (raw)", assetAmount);

        // Sending requires the CLI --broadcast flag; omit it for simulation.
        vm.startBroadcast(privateKey);
        boringVault.exit(HOLDER, USDAI, assetAmount, HOLDER, withdrawShares);
        vm.stopBroadcast();

        require(boringVault.balanceOf(HOLDER) == 0, "Holder shares not fully burned");
        require(USDAI.balanceOf(HOLDER) == assetsBefore + assetAmount, "Payout mismatch");
        require(boringVault.totalSupply() == supplyBefore - withdrawShares, "Supply mismatch");
        require(USDAI.balanceOf(address(boringVault)) == vaultAssetsBefore - assetAmount, "Vault assets mismatch");
        console.log("PASS: single holder redemption, payout and supply checks");
    }
}

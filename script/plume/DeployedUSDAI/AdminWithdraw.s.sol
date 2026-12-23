// SPDX-License-Identifier: Apache-2.0
// Dry run (no broadcast):
// source .env
// FOUNDRY_EVM_VERSION=cancun forge script script/plume/DeployedUSDAI/AdminWithdraw.s.sol:USDAIAdminWithdrawScript --skip test -vv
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

contract USDAIAdminWithdrawScript is Script, PlumeAddresses, ContractNames, MerkleTreeHelper {
    using FixedPointMathLib for uint256;

    // Contract instances
    Deployer public deployer;
    BoringVault boringVault;
    TellerWithMultiAssetSupport teller;
    ArcticArchitectureLens lens;
    AccountantWithRateProviders accountant;

    address[] holders;
    uint256[] beforeShares;
    uint256[] beforeAssets;
    uint256 totalShares;
    uint256 totalAssets;
    uint256 holderCount;

    function excluded(address holder) public pure returns (bool) {
        return
            holder == 0x1DB629316B3fB6B026f9ebD5c379a72235a4d5E9 || holder == 0x139450C2dCeF827C9A2a0Bb1CB5506260940c9fd;
    }

    function setUp() public {
        vm.createSelectFork("plume");
        setSourceChainName("plume");
        deployer = Deployer(getAddress(sourceChain, "deployerAddress"));

        // Initialize contract instances
        boringVault = BoringVault(payable(previoussuperUSD));
        teller = TellerWithMultiAssetSupport(deployer.getAddress(UsdaiVaultTellerName));
        lens = ArcticArchitectureLens(deployer.getAddress(UsdaiArcticArchitectureLensName));
        accountant = AccountantWithRateProviders(deployer.getAddress(UsdaiVaultAccountantName));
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
        require(address(accountant.base()) == address(PUSD), "Wrong base asset");
        // Current snapshot: 5 holders, including the excluded solver and sSuperUSD vault.
        // Read live balances below; explorer balances are informational only.
        holders = vm.parseJsonAddressArray(vm.readFile("script/plume/DeployedUSDAI/holders/superUSD.json"), ".holders");
        beforeShares = new uint256[](holders.length);
        beforeAssets = new uint256[](holders.length);
        totalShares = 0;
        totalAssets = 0;
        holderCount = 0;
        uint256 rate = accountant.getRateInQuoteSafe(PUSD);
        uint256 oneShare = 10 ** boringVault.decimals();
        uint256 allHolderShares;
        for (uint256 i; i < holders.length; ++i) {
            require(holders[i] != address(0) && holders[i] != address(boringVault), "Invalid holder");
            for (uint256 j; j < i; ++j) {
                require(holders[i] != holders[j], "Duplicate holder");
            }
            beforeShares[i] = boringVault.balanceOf(holders[i]);
            beforeAssets[i] = PUSD.balanceOf(holders[i]);
            allHolderShares += beforeShares[i];
            if (excluded(holders[i]) || beforeShares[i] == 0) continue;
            uint256 amount = beforeShares[i].mulDivDown(rate, oneShare);
            require(amount > 0, "Zero payout");
            totalShares += beforeShares[i];
            totalAssets += amount;
            ++holderCount;
        }
        uint256 supplyBefore = boringVault.totalSupply();
        uint256 assetsBefore = PUSD.balanceOf(address(boringVault));
        require(allHolderShares == supplyBefore, "Holder list incomplete at fork block");
        require(assetsBefore >= totalAssets, "Insufficient pUSD liquidity");
        console.log("Fork block", block.number);
        console.log("Admin", admin);
        console.log("Rate (raw)", rate);
        console.log("Listed holders", holders.length);
        console.log("Holders to redeem", holderCount);

        // Sending requires the CLI --broadcast flag; omit it for simulation.
        vm.startBroadcast(privateKey);
        for (uint256 i; i < holders.length; ++i) {
            if (excluded(holders[i]) || beforeShares[i] == 0) continue;
            uint256 assetAmount = beforeShares[i].mulDivDown(rate, oneShare);
            boringVault.exit(holders[i], PUSD, assetAmount, holders[i], beforeShares[i]);
            console.log("Redeemed holder", holders[i]);
            console.log("  superUSD burned (raw)", beforeShares[i]);
            console.log("  pUSD paid (raw)", assetAmount);
        }
        vm.stopBroadcast();

        for (uint256 i; i < holders.length; ++i) {
            bool skip = excluded(holders[i]) || beforeShares[i] == 0;
            require(boringVault.balanceOf(holders[i]) == (skip ? beforeShares[i] : 0), "Share balance mismatch");
            uint256 payout = skip ? 0 : beforeShares[i].mulDivDown(rate, oneShare);
            require(PUSD.balanceOf(holders[i]) == beforeAssets[i] + payout, "Payout mismatch");
        }
        require(boringVault.totalSupply() == supplyBefore - totalShares, "Supply mismatch");
        require(PUSD.balanceOf(address(boringVault)) == assetsBefore - totalAssets, "Vault assets mismatch");
        console.log("Redeemed holders", holderCount);
        console.log("Total superUSD burned (raw)", totalShares);
        console.log("Total pUSD paid (raw)", totalAssets);
        console.log("Remaining superUSD supply (raw)", boringVault.totalSupply());
        console.log("PASS: all balance, supply, liquidity and exclusion checks");
    }
}

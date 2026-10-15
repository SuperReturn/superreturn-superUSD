// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.21;

import {Deployer} from "src/helper/Deployer.sol";
import {RolesAuthority, Authority} from "@solmate/auth/authorities/RolesAuthority.sol";
import {ContractNames} from "resources/ContractNames.sol";
// import {MainnetAddresses} from "test/resources/MainnetAddresses.sol";
import {PlumeAddresses} from "test/resources/PlumeAddresses.sol";
import {LayerZeroTeller} from
    "src/base/Roles/CrossChain/Bridges/LayerZero/LayerZeroTeller.sol";
import "forge-std/Script.sol";
import "forge-std/StdJson.sol";
import {MerkleTreeHelper} from "test/resources/MerkleTreeHelper/MerkleTreeHelper.sol";
import {console} from "forge-std/console.sol";
/**
 *  source .env && forge script script/DeployLayerZeroTeller.s.sol:DeployLayerZeroTellerScript --with-gas-price 15000000000 --broadcast --verify
 * @dev Optionally can change `--with-gas-price` to something more reasonable
 */
contract DeployLayerZeroTellerScript is Script, ContractNames, PlumeAddresses, MerkleTreeHelper {
    uint256 public privateKey;

    // Contracts to deploy
    RolesAuthority public rolesAuthority;
    Deployer public deployer;
    LayerZeroTeller public layerZeroTeller;
    address internal weth = 0xca59cA09E5602fAe8B629DeE83FfA819741f14be;
    address internal boringVault; 
    address internal accountant;
    address internal lzEndPoint = 0xC1b15d3B262bEeC0e3565C11C9e0F6134BdaCB36;
    uint8 public constant MINTER_ROLE = 2;
    uint8 public constant BURNER_ROLE = 3;

    function setUp() external {
        privateKey = vm.envUint("PRIVATE_KEY");
        vm.createSelectFork("plume");
        setSourceChainName(plume);
        deployer = Deployer(getAddress(sourceChain, "deployerAddress"));
        boringVault = previoussSuperUSD;
        accountant = deployer.getAddress(sUsdaiVaultAccountantName);
        rolesAuthority = RolesAuthority(deployer.getAddress(sUsdaiVaultRolesAuthorityName));
    }

    function run() external {
        bytes memory creationCode;
        bytes memory constructorArgs;
        vm.startBroadcast(privateKey);
        uint256 verifyAddresses = 2; // 1 to verify SuperUSD addresses, 2 to verify sSuperUSD addresses, 0 for neither
        // note these addresses will be different because weth is different

        creationCode = type(LayerZeroTeller).creationCode;
        constructorArgs = abi.encode(dev1Address, boringVault, accountant, weth, lzEndPoint, dev1Address, address(0));
        address predicted = deployer.getAddress(sUsdaiLayerZeroTellerName);
        console.log("predicted sUSDAI LayerZeroTeller:", predicted);
        layerZeroTeller = LayerZeroTeller(
            deployer.deployContract(sUsdaiLayerZeroTellerName, creationCode, constructorArgs, 0)
        );
        
        layerZeroTeller.setAuthority(rolesAuthority);
        // rolesAuthority.setUserRole(address(layerZeroTeller), MINTER_ROLE, true);
        // rolesAuthority.setUserRole(address(layerZeroTeller), BURNER_ROLE, true);
        layerZeroTeller.setChainGasLimit(layerZeroArbitrumEndpointId, 1000000);

        vm.stopBroadcast();
    }
}

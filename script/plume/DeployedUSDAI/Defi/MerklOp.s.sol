// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.21;
import "forge-std/Script.sol";
import {PlumeAddresses} from "test/resources/PlumeAddresses.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";
import {MerkleProofLib} from "@solmate/utils/MerkleProofLib.sol";
import {BoringVault} from "src/base/BoringVault.sol";
import {ManagerWithMerkleVerification} from "src/base/Roles/ManagerWithMerkleVerification.sol";
import {SafeTransferLib} from "@solmate/utils/SafeTransferLib.sol";
import {FixedPointMathLib} from "@solmate/utils/FixedPointMathLib.sol";
import {ERC20} from "@solmate/tokens/ERC20.sol";
import {MerkleTreeHelper} from "test/resources/MerkleTreeHelper/MerkleTreeHelper.sol";
import {ContractNames} from "resources/ContractNames.sol";
import {Deployer} from "src/helper/Deployer.sol";
import {console} from "forge-std/console.sol";

/*
notice possible issues:
1. sepolia operation is totally diff from mainnet, need to rewrite all logic for mainnet
example tx: https://sepolia.etherscan.io/tx/0x563c1e3daaeb60ac16d203040f2aeb9c15b25dc96f8c2be071b36af9625e6a87
*/

contract MerklOp is Script, PlumeAddresses, MerkleTreeHelper, ContractNames {
    using SafeTransferLib for ERC20;
    using FixedPointMathLib for uint256;
    using Address for address;

    Deployer public deployer;
    BoringVault vault;
    ManagerWithMerkleVerification manager;

    function setUp() external {
        vm.createSelectFork("plume");
        setSourceChainName("plume");
        
        deployer = Deployer(getAddress(sourceChain, "deployerAddress"));
        vault = BoringVault(payable(previoussuperUSD));
        manager = ManagerWithMerkleVerification(deployer.getAddress(UsdaiVaultManagerName));
    }

    function run() public {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        // address auth = vm.addr(privateKey);

        // uint256 strategist = vm.envUint("PLUME_STRATEGIST_MERKL");
        
        vm.startBroadcast(privateKey);
        
        setAddress(true, plume, "boringVault", previoussuperUSD);
        setAddress(true, plume, "managerAddress", deployer.getAddress(UsdaiVaultManagerName));
        setAddress(true, plume, "accountantAddress", deployer.getAddress(UsdaiVaultAccountantName));
        setAddress(true, plume, "rawDataDecoderAndSanitizer", deployer.getAddress(UsdaiMerklDecoderAndSanitizerName));

        /*
        claim params:
        https://api.merkl.xyz/v4/users/0x15f3Ee2F609FBAe0bC48E3a071D66DD917C682EB/rewards?chainId=98866
        amount and proofs should be exactly same, otherwise it will revert
        */
        uint256[] memory amounts = new uint256[](1);
        // Cumulative nOPAL entitlement from the Merkl API; keep paired with proofs below.
        amounts[0] = 401982543;

        // 1. Create merkle tree leaves for allowed actions
        ManageLeaf[] memory leafs = new ManageLeaf[](128);

        address[] memory tokens = new address[](1);
        tokens[0] = 0x119Dd7dAFf816f29D7eE47596ae5E4bdC4299165; // nOPAL (6 decimals)

        _addMerklLeafs(leafs, merklDistributor, tokens);

        // 2. Generate the merkle tree and get the root
        bytes32[][] memory manageTree = _generateMerkleTree(leafs);

        // 3. Generate proofs for the actions you want to execute. Check USDAILeafs.json for the leafs operation order
        uint256 opsAmt = 1;
        ManageLeaf[] memory manageLeafs = new ManageLeaf[](opsAmt);
        manageLeafs[0] = leafs[0];

        bytes32[][] memory manageProofs = _getProofsUsingTree(manageLeafs, manageTree);

        // 4. Prepare the action data
        address[] memory targets = new address[](opsAmt);
        targets[0] = merklDistributor;

        bytes[] memory targetData = new bytes[](opsAmt);

        address[] memory users = new address[](1);
        users[0] = address(vault);

        bytes32[][] memory proofs = new bytes32[][](1);
        proofs[0] = new bytes32[](17);
        proofs[0][0] = 0x242c2e7d5fe2e9ac9c747438c3fb64e0b889dee29df0a7da3f0e282a94a79ab8;
        proofs[0][1] = 0x5afeaf12a763a2fe77aabe012c96f7bde33c5c0d8efb56123d2b31464fed6a4c;
        proofs[0][2] = 0x69a983c91f026ce68e33c0ccf8f897a5a01a4369e0696ffaa431e5822a0ba5db;
        proofs[0][3] = 0x530549c761f382a93f497830d320a5872ef188d517c0f8b66ee4c0a1dca9ef58;
        proofs[0][4] = 0x2441c55e61ecd57ca6c917edce2ce5c521512928ba3dd15ced60637d9429973c;
        proofs[0][5] = 0xcd8cf64bbb3026f2d1a155221b84790e856e55b21aa4a27ca5789d71b173d01c;
        proofs[0][6] = 0x3621e5e35c650690a4d7c86ec1a7de5c049ed7375f9999d0b2910ab69c231957;
        proofs[0][7] = 0xd4e2a529f2a612a6c74f7d03aa67f87e67a3f425a24d945f2dfe19dc8d435c90;
        proofs[0][8] = 0xc391cf330600c3af011492ddcf1c9f53eac11d08f169bf20a732ae8de7e89665;
        proofs[0][9] = 0xf9166ba9ec55d6edd9e82f27f212828e315b3c8fdad596312c76511ede30d459;
        proofs[0][10] = 0x090ab345902eed97cbbc13d12280468dc8917b04ab88b67040cfe84068947295;
        proofs[0][11] = 0xaaf57602b235df03ac67fd29c16fea74d23fea1f4490a013252967cff0440ca5;
        proofs[0][12] = 0xd46f5d2c01136f7d644835faa124f4469fa684adcbd7bec08ccdbf9041ee36b1;
        proofs[0][13] = 0x42f4eca0f8a118fe98a87aa2cce1c639825ef05d15d7b978adf87c918134452e;
        proofs[0][14] = 0xaf9ea70fa86003e7672273d216e9e1a2edf755cba91045aaf8eea434244e0f8b;
        proofs[0][15] = 0x1e93866c595b590693cd33b6cd62a12a6faaa97875295a27913c845c075668ba;
        proofs[0][16] = 0x4749c1662cde93a50ee29ecf96ba0bc8744c34c7038782c1e05a31081ba81270;

        targetData[0] = abi.encodeWithSignature(
            "claim(address[],address[],uint256[],bytes32[][])",
            users,
            tokens,
            amounts,
            proofs
        );

        address[] memory decodersAndSanitizers = new address[](opsAmt);  
        decodersAndSanitizers[0] = deployer.getAddress(UsdaiMerklDecoderAndSanitizerName);

        uint256[] memory values = new uint256[](opsAmt);

        // extra
        string memory filePath = "./leafs/MerklLeafs.json";
        bytes32 merkleRoot = manageTree[manageTree.length - 1][0];

        _generateLeafs(filePath, leafs, merkleRoot, manageTree);

        // try to less the var number to prevent "Stack too deep" error
        manager.setManageRoot(vm.addr(vm.envUint("PLUME_STRATEGIST_MERKL")), merkleRoot);

        vm.stopBroadcast();
        vm.startBroadcast(vm.envUint("PLUME_STRATEGIST_MERKL"));

        uint256 balanceBefore = ERC20(tokens[0]).balanceOf(address(vault));

        // 5. Execute the actions through the manager
        manager.manageVaultWithMerkleVerification(
            manageProofs,
            decodersAndSanitizers,
            targets,
            targetData,
            values
        );

        uint256 claimedAmount = ERC20(tokens[0]).balanceOf(address(vault)) - balanceBefore;
        require(claimedAmount > 0, "No nOPAL claimed");
        console.log("nOPAL claimed (6 decimals):", claimedAmount);

        vm.stopBroadcast();
    }
}

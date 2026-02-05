// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// Unit test = “Does my logic work?”
// Integration test = “Does this work with real infra?”

import {Test} from "forge-std/Test.sol";
// import {DeployCasino} from "script/DeployCasino.s.sol";
import {Casino} from "src/Casino.sol";
import {VRFCoordinatorV2_5Mock} from "@chainlink/contracts/src/v0.8/vrf/mocks/VRFCoordinatorV2_5Mock.sol";

contract CasinoTest is Test {
    Casino casino;
    VRFCoordinatorV2_5Mock mock;
    uint32 constant sCallBackGasLimit = 500000;
    bytes32 constant skeyhash = "";

    /* VRF Mock Values */
    uint96 public constant MOCK_BASE_FEE = 0.25 ether;
    uint96 public constant MOCK_GAS_PRICE_LINK = 1e9;
    int256 public constant MOCK_WEI_PER_UNIT_LINK = 4e15;

    /* Test Values*/
    address player = address(1);
    uint256 constant BET = 0.1 ether;

    function setUp() external {
        // Deploy a Mock VRF
        mock = new VRFCoordinatorV2_5Mock(MOCK_BASE_FEE, MOCK_GAS_PRICE_LINK, MOCK_WEI_PER_UNIT_LINK);
        // Call it's Function to Create Subscription
        uint256 subId = mock.createSubscription();
        // Fund Sunbscription
        mock.fundSubscription(subId, 10 ether);

        // Deploy Casino w
        casino = new Casino(address(mock), subId, skeyhash, sCallBackGasLimit);
        // deploy casino with  subscription id
        // casino = deploycasino.deployCasino(subId);

        // Add Consumer
        mock.addConsumer(subId, address(casino));

        // fund test accounts
        vm.deal(player, 1 ether);
        vm.deal(address(this), 10 ether);

        // fund casino liquidity
        (bool sent,) = address(casino).call{value: 5 ether}("");
        require(sent);
    }

    /* ---------- BASIC ENTRY ---------- */

    function testPlayerCanPlaceBet() external {
        vm.prank(player);
        casino.rollDice{value: BET}(4);

        assertTrue(true);
    }
}

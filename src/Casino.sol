// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

// Project behavior overview
// 1. User selects a dice number between 1 and 6
// 2. User sends ETH as a bet
// 3. Contract locks the bet and requests randomness
// 4. Chainlink VRF generates a fair random number
// 5. Dice roll result is derived from randomness
// 6. Contract compares result with user's choice
// 7. If matched, user wins and receives payout
// 8. Otherwise, the contract keeps the bet
// 9. House edge ensures long-term contract solvency

// Who is allowed to send randomness?
import {VRFConsumerBaseV2Plus} from "@chainlink/contracts/src/v0.8/vrf/dev/VRFConsumerBaseV2Plus.sol";
// How do I ask for randomness correctly?
import {VRFV2PlusClient} from "@chainlink/contracts/src/v0.8/vrf/dev/libraries/VRFV2PlusClient.sol";

contract Casino is VRFConsumerBaseV2Plus {
    /* Errors */
    error Casino__EnterValueBetween1and6();
    error Casino__EntryAmountGreaterThanZero();
    error Casino__NotOwner();
    error Casino__NotWinner();
    error Casino__BetTooLarge();
    error Casino__NotEnoughLiquidity();
    error Casino__ActiveBetExists();

    /* Variables */
    // Contract Variables
    address payable immutable I_OWNER;
    uint256 constant MAX_BET = 0.5 ether;

    // VRF Variables
    uint16 private constant REQUEST_CONFIRMATIONS = 3; // how many blocks before VRF responds
    uint32 private constant NUM_WORDS = 1; // how many random numbers you want
    uint256 private immutable I_SUBSCRIPTION_ID; // who pays
    bytes32 private immutable I_KEYHASH; // which VRF oracle network
    uint32 private immutable I_CALLBACK_GAS_LIMIT; // how much gas VRF can use when calling back

    // mappings
    // store who rolled the dice
    mapping(uint256 => address) private s_rollers;
    // Store last dice roll result
    mapping(address => uint256) private s_results;
    // Store the player Choice
    mapping(address => uint8) private s_playerChoice;
    // Store the Player Amount Bet
    mapping(address => uint256) private s_playerBet;
    // Track if player has an active bet
    mapping(address => bool) private s_hasActiveBet;
    // Keep track of Winners and amount
    mapping(address => uint256) private s_Winners;

    // events
    event DiceRolled(uint256 indexed requestId, address indexed roller);
    event DiceLanded(uint256 indexed requestId, uint256 indexed result);

    // constructor
    constructor(address vrfCoordinator, uint256 subscriptionId, bytes32 gasLane, uint32 callbackGasLimit)
        VRFConsumerBaseV2Plus(vrfCoordinator)
    {
        I_SUBSCRIPTION_ID = subscriptionId;
        I_KEYHASH = gasLane;
        I_CALLBACK_GAS_LIMIT = callbackGasLimit;
        I_OWNER = payable(msg.sender);
    }

    /* Modifiers */
    modifier OwnerOnly() {
        _ownerOnly();
        _;
    }

    modifier onlyWinner() {
        _onlyWinner();
        _;
    }

    function _ownerOnly() internal view {
        if (msg.sender != I_OWNER) {
            revert Casino__NotOwner();
        }
    }

    function _onlyWinner() internal view {
        if (s_Winners[msg.sender] <= 0) {
            revert Casino__NotWinner();
        }
    }
    fallback() external payable {}

    receive() external payable {}

    //roll dice
    // Player chooses a number (1–12) and sends ETH
    // Requests randomness from Chainlink VRF
    function rollDice(uint8 choice) external payable {
        if (s_hasActiveBet[msg.sender] == true) {
            revert Casino__ActiveBetExists();
        }
        if (choice < 1 || choice > 6) {
            revert Casino__EnterValueBetween1and6();
        }
        if (msg.value <= 0) {
            revert Casino__EntryAmountGreaterThanZero();
        }
        if (msg.value > MAX_BET) {
            revert Casino__BetTooLarge();
        }

        uint256 maxPayout = msg.value * 5;
        if (address(this).balance < maxPayout) {
            revert Casino__NotEnoughLiquidity();
        }

        uint256 requestId = s_vrfCoordinator.requestRandomWords(
            VRFV2PlusClient.RandomWordsRequest({
                keyHash: I_KEYHASH,
                subId: I_SUBSCRIPTION_ID,
                requestConfirmations: REQUEST_CONFIRMATIONS,
                callbackGasLimit: I_CALLBACK_GAS_LIMIT,
                numWords: NUM_WORDS,
                // Set nativePayment to true to pay for VRF requests with Sepolia ETH instead of LINK
                extraArgs: VRFV2PlusClient._argsToBytes(VRFV2PlusClient.ExtraArgsV1({nativePayment: false}))
            })
        );

        // Store the player’s choice
        s_playerChoice[msg.sender] = choice;

        // Make Player bet active
        s_hasActiveBet[msg.sender] = true;

        // Store the amount Player Bet
        s_playerBet[msg.sender] = msg.value;

        address roller = msg.sender;
        s_rollers[requestId] = roller;
        emit DiceRolled(requestId, roller);
    }

    // The function that the Oracle uses to send the result back
    // Called by Chainlink VRF
    // Uses randomness to compute dice roll
    // Determines win or loss
    function fulfillRandomWords(uint256 requestId, uint256[] calldata randomWords) internal override {
        // transform the result to 1 to 6
        uint256 d6Value = (randomWords[0] % 6) + 1;

        // assign the transformed value to the address in the s_results mapping variable
        s_results[s_rollers[requestId]] = d6Value;

        // emitting event to signal that dice landed
        emit DiceLanded(requestId, d6Value);

        address player = s_rollers[requestId];

        if (d6Value == s_playerChoice[player]) {
            s_Winners[player] += s_playerBet[player] * 5;
        }
        s_hasActiveBet[player] = false;
    }

    // withdrawWinnings
    // Allows player to withdraw ETH if they won
    // only Winner Can Withdraw
    function withdrawWinnings() external onlyWinner {
        uint256 amount = s_Winners[msg.sender];

        // reset state first
        s_playerBet[msg.sender] = 0;
        s_Winners[msg.sender] = 0;

        // Transfer amount
        (bool sent,) = msg.sender.call{value: amount}("");
        require(sent, "Transfer failed.");
    }

    // withdrawHouseFunds
    // Allows owner to withdraw excess ETH
    function withdrawHouseFunds(uint256 amount) external OwnerOnly {}

    // getDiceResult
    // Returns the last dice roll result for a player
    function getDiceResult(address player) external view returns (uint256) {
        return s_results[player];
    }
}

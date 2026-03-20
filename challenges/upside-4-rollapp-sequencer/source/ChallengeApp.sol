// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.24;

import "./StateStorage.sol";
import "./Sequencer.sol";
import "./RollApp.sol";

import "./Interface/IStateStorage.sol";
import "./Interface/ISequencer.sol";

contract ChallengeApp {
    uint256 internal constant STATE_COUNT = 5;
    uint256 internal constant PRIME_LEAF_INDEX = 0;
    uint256 internal constant CACHE_LEAF_INDEX = 1;
    uint256 internal constant ARM_LEAF_INDEX = 2;
    uint256 internal constant REVEAL_LEAF_INDEX = 3;
    uint256 internal constant SOLVE_LEAF_INDEX = 4;

    uint8 internal constant PRIME_STAGE_MASK = 0x01;
    uint8 internal constant CACHE_STAGE_MASK = 0x03;
    uint8 internal constant ARM_STAGE_MASK = 0x07;
    uint8 internal constant REVEAL_STAGE_MASK = 0x0F;
    uint8 internal constant FULL_STAGE_MASK = 0x1F;
    uint8 internal constant MANIFEST_PRIME_MASK = 0x01;
    uint8 internal constant MANIFEST_CACHE_MASK = 0x03;
    uint8 internal constant MANIFEST_ARM_MASK = 0x07;
    uint8 internal constant MANIFEST_REVEAL_MASK = 0x0F;
    uint8 internal constant MANIFEST_FULL_MASK = 0x1F;

    address public rollApp_;
    address public stateStorage_;
    address public sequencer_;
    address public challenger;
    bool initialized;

    error InvalidCaller();
    error InvalidSolution();
    error InvalidRollAppCaller();
    error ProofOracleDisabled();

    mapping(address => bool) internal _rollAppStatesReceived;
    mapping(address => uint8) internal _rollAppStageMask;
    mapping(address => bytes32) internal _rollAppStageDigest;
    mapping(address => uint8) internal _routeManifestMask;
    mapping(address => bytes32) internal _routeManifestAnchor;
    mapping(address => bytes32) internal _routeWindowStageDigest;
    mapping(address => bytes32) internal _routeWindowAnchor;

    event Register(address indexed challenger, bool indexed initialized);
    event RouteManifestBound(address indexed learner, uint8 indexed manifestMask, bytes32 anchor);
    event RouteWindowBound(address indexed learner, bytes32 anchor);

    struct RouteStageFrame {
        uint8 requiredMask;
        uint8 nextMask;
        bytes32 expectedSalt;
        bytes32 expectedCurrentDigest;
        bytes32 nextDigest;
    }

    modifier isInitialized() {
        require(!initialized, "Challenge already initialized");
        _;
    }

    constructor() payable {
        StateStorage stateStorage = new StateStorage();
        Sequencer sequencer = new Sequencer(address(stateStorage));
        RollApp rollApp = new RollApp(0x400, address(stateStorage), address(sequencer));
        stateStorage.initialize(address(rollApp), address(sequencer));
        sequencer.setRollApp(address(rollApp));

        rollApp_ = address(rollApp);
        stateStorage_ = address(stateStorage);
        sequencer_ = address(sequencer);
    }

    function createState(address submitter, uint256 index)
        internal
        view
        returns (IStateStorage.State memory)
    {
        return IStateStorage.State({
            _submitter: submitter,
            _blockHeight: index,
            _dst: address(this),
            _data: _buildRawRouteState(submitter, index)
        });
    }

    function routeRollAppData(bytes32) external view onlyRollApp returns (bool) {
        return true;
    }

    function bindPrimeManifest(bytes32 note) external returns (bytes32 anchor) {
        address player = _activeManifestLearner();
        if (_routeManifestMask[player] != 0 || _rollAppStageMask[player] != 0) {
            revert InvalidSolution();
        }
        if (note != _previewPrimeManifestNote(player)) {
            revert InvalidSolution();
        }

        anchor = _advanceManifest(player, 0, MANIFEST_PRIME_MASK, note, _previewPrimeDigest(player));
    }

    function bindCacheManifest(bytes32 note) external returns (bytes32 anchor) {
        address player = _activeManifestLearner();
        if (note != _previewCacheManifestNote(player)) {
            revert InvalidSolution();
        }

        anchor = _advanceManifest(
            player, MANIFEST_PRIME_MASK, MANIFEST_CACHE_MASK, note, _previewCacheDigest(player)
        );
    }

    function bindArmManifest(bytes32 note) external returns (bytes32 anchor) {
        address player = _activeManifestLearner();
        if (note != _previewArmManifestNote(player)) {
            revert InvalidSolution();
        }

        anchor = _advanceManifest(player, MANIFEST_CACHE_MASK, MANIFEST_ARM_MASK, note, _previewArmDigest(player));
    }

    function bindRevealManifest(bytes32 note) external returns (bytes32 anchor) {
        address player = _activeManifestLearner();
        if (note != _previewRevealManifestNote(player)) {
            revert InvalidSolution();
        }

        anchor = _advanceManifest(
            player, MANIFEST_ARM_MASK, MANIFEST_REVEAL_MASK, note, _previewRevealDigest(player)
        );
    }

    function sealRouteManifest(bytes32 note) external returns (bytes32 anchor) {
        address player = _activeManifestLearner();
        if (note != _previewSolveManifestNote(player)) {
            revert InvalidSolution();
        }

        anchor = _advanceManifest(
            player, MANIFEST_REVEAL_MASK, MANIFEST_FULL_MASK, note, _previewSolveDigest(player)
        );
    }

    function stageRouteWindow(bytes32 note) external returns (bytes32 stageDigest) {
        address player = _activeManifestLearner();
        if (_routeManifestMask[player] != MANIFEST_FULL_MASK || _rollAppStageMask[player] != 0) {
            revert InvalidSolution();
        }
        if (note != _previewRouteWindowStageNote(player)) {
            revert InvalidSolution();
        }

        stageDigest = _deriveRouteWindowStageDigest(player, note);
        _routeWindowStageDigest[player] = stageDigest;
        emit RouteWindowBound(player, stageDigest);
    }

    function sealRouteWindow(bytes32 note) external returns (bytes32 anchor) {
        address player = _activeManifestLearner();
        if (_routeWindowStageDigest[player] == bytes32(0) || _rollAppStageMask[player] != 0) {
            revert InvalidSolution();
        }
        if (note != _previewRouteWindowSealNote(player)) {
            revert InvalidSolution();
        }

        anchor = _deriveRouteWindowAnchor(player, note);
        _routeWindowAnchor[player] = anchor;
        emit RouteWindowBound(player, anchor);
    }

    function primeRollAppData(bytes32 salt) external onlyRollApp returns (bool) {
        address player = tx.origin;
        _applyRouteStage(player, salt, _buildPrimeStageFrame(player));
        return true;
    }

    function cacheRollAppData(bytes32 salt) external onlyRollApp returns (bool) {
        address player = tx.origin;
        _applyRouteStage(player, salt, _buildCacheStageFrame(player));
        return true;
    }

    function armRollAppData(bytes32 salt) external onlyRollApp returns (bool) {
        address player = tx.origin;
        _applyRouteStage(player, salt, _buildArmStageFrame(player));
        return true;
    }

    function revealRollAppData(bytes32 salt) external onlyRollApp returns (bool) {
        address player = tx.origin;
        _applyRouteStage(player, salt, _buildRevealStageFrame(player));
        return true;
    }

    function recvRollAppData(bytes32 salt) external onlyRollApp returns (bool) {
        address player = tx.origin;
        _applyRouteStage(player, salt, _buildSolveStageFrame(player));
        return true;
    }

    function name() external pure returns (string memory) {
        return "RollApp Sequencer Challenge";
    }

    function isSolved() external view returns (bool) {
        return _rollAppStatesReceived[challenger];
    }

    function register() external isInitialized returns (uint256) {
        if (msg.sender != tx.origin) {
            revert InvalidCaller();
        }

        initialized = true;
        challenger = msg.sender;
        _seedChallengeState(msg.sender);

        emit Register(challenger, initialized);
        return uint256(uint160(challenger));
    }

    modifier onlyRollApp() {
        if (msg.sender != rollApp_) {
            revert InvalidRollAppCaller();
        }
        _;
    }

    function getRoot(bytes32[] memory data) public pure returns (bytes32) {
        if (data.length == 1) {
            return data[0];
        }
        while (data.length > 1) {
            data = hashLevel(data);
        }
        return data[0];
    }

    function getProof(bytes32[] memory data, uint256 node)
        public
        pure
        returns (bytes32[] memory result)
    {
        data;
        node;
        revert ProofOracleDisabled();
    }

    function hashLeafPairs(bytes32 left, bytes32 right) public pure returns (bytes32 _hash) {
        assembly {
            switch lt(left, right)
            case 0 {
                mstore(0x0, right)
                mstore(0x20, left)
            }
            default {
                mstore(0x0, left)
                mstore(0x20, right)
            }
            _hash := keccak256(0x0, 0x40)
        }
    }

    function hashLevel(bytes32[] memory data) private pure returns (bytes32[] memory) {
        bytes32[] memory result;

        unchecked {
            uint256 length = data.length;
            if (length & 0x1 == 1) {
                result = new bytes32[](length / 2 + 1);
                result[result.length - 1] = hashLeafPairs(data[length - 1], bytes32(0));
            } else {
                result = new bytes32[](length / 2);
            }

            uint256 pos = 0;
            for (uint256 i = 0; i < length - 1; i += 2) {
                result[pos] = hashLeafPairs(data[i], data[i + 1]);
                ++pos;
            }
        }
        return result;
    }

    function log2ceil(uint256 x) public pure returns (uint256) {
        uint256 ceil = 0;
        uint256 pOf2;

        assembly {
            pOf2 := eq(and(add(not(x), 1), x), x)
        }

        unchecked {
            while (x > 0) {
                x >>= 1;
                ceil++;
            }
            ceil -= pOf2;
        }
        return ceil;
    }

    function log2ceilBitMagic(uint256 x) public pure returns (uint256) {
        if (x <= 1) {
            return 0;
        }
        uint256 msb = 0;
        uint256 _x = x;
        if (x >= 2 ** 128) {
            x >>= 128;
            msb += 128;
        }
        if (x >= 2 ** 64) {
            x >>= 64;
            msb += 64;
        }
        if (x >= 2 ** 32) {
            x >>= 32;
            msb += 32;
        }
        if (x >= 2 ** 16) {
            x >>= 16;
            msb += 16;
        }
        if (x >= 2 ** 8) {
            x >>= 8;
            msb += 8;
        }
        if (x >= 2 ** 4) {
            x >>= 4;
            msb += 4;
        }
        if (x >= 2 ** 2) {
            x >>= 2;
            msb += 2;
        }
        if (x >= 2 ** 1) {
            msb += 1;
        }

        uint256 lsb = (~_x + 1) & _x;
        if ((lsb == _x) && (msb > 0)) {
            return msb;
        } else {
            return msb + 1;
        }
    }

    function _seedChallengeState(address player) internal {
        IStateStorage.State[] memory stateStorages = new IStateStorage.State[](STATE_COUNT);
        bytes32[] memory statesLeaves = new bytes32[](STATE_COUNT);

        StateStorage(stateStorage_).setStateNonce(STATE_COUNT - 1);
        for (uint256 i = 0; i < STATE_COUNT; ++i) {
            IStateStorage.State memory state = _buildRoutedState(player, i);
            stateStorages[i] = state;
            statesLeaves[i] =
                keccak256(abi.encodePacked(ISequencer(sequencer_).compressStateCommitments(state)));
        }

        ISequencer(sequencer_).setStateCommitments(stateStorages);
        ISequencer(sequencer_).setMerkleProofRoot(getRoot(statesLeaves));
    }

    function _buildRawRouteState(address player, uint256 index)
        internal
        view
        returns (bytes memory)
    {
        bytes memory executedData =
            abi.encodeCall(this.routeRollAppData, (_deriveStateSalt(player, index)));
        return _invertFormattedData(executedData);
    }

    function _deriveStateSalt(address player, uint256 index) internal view returns (bytes32) {
        if (index == PRIME_LEAF_INDEX) {
            return _derivePrimeSalt(player);
        }
        if (index == CACHE_LEAF_INDEX) {
            return _deriveCacheSalt(player);
        }
        if (index == ARM_LEAF_INDEX) {
            return _deriveArmSalt(player);
        }
        if (index == REVEAL_LEAF_INDEX) {
            return _deriveRevealSalt(player);
        }
        if (index == SOLVE_LEAF_INDEX) {
            return _deriveSolveSalt(player);
        }

        revert InvalidSolution();
    }

    function _buildPrimeStageFrame(address player) internal view returns (RouteStageFrame memory frame) {
        bytes32 salt = _derivePrimeSalt(player);
        frame = RouteStageFrame({
            requiredMask: 0,
            nextMask: PRIME_STAGE_MASK,
            expectedSalt: salt,
            expectedCurrentDigest: bytes32(0),
            nextDigest: _derivePrimeDigest(player, salt)
        });
    }

    function _buildCacheStageFrame(address player) internal view returns (RouteStageFrame memory frame) {
        bytes32 previousDigest = _previewPrimeDigest(player);
        bytes32 salt = _deriveCacheSalt(player);
        frame = RouteStageFrame({
            requiredMask: PRIME_STAGE_MASK,
            nextMask: CACHE_STAGE_MASK,
            expectedSalt: salt,
            expectedCurrentDigest: previousDigest,
            nextDigest: _deriveCacheDigest(player, salt, previousDigest)
        });
    }

    function _buildArmStageFrame(address player) internal view returns (RouteStageFrame memory frame) {
        bytes32 previousDigest = _previewCacheDigest(player);
        bytes32 salt = _deriveArmSalt(player);
        frame = RouteStageFrame({
            requiredMask: CACHE_STAGE_MASK,
            nextMask: ARM_STAGE_MASK,
            expectedSalt: salt,
            expectedCurrentDigest: previousDigest,
            nextDigest: _deriveArmDigest(player, salt, previousDigest)
        });
    }

    function _buildRevealStageFrame(address player) internal view returns (RouteStageFrame memory frame) {
        bytes32 previousDigest = _previewArmDigest(player);
        bytes32 salt = _deriveRevealSalt(player);
        frame = RouteStageFrame({
            requiredMask: ARM_STAGE_MASK,
            nextMask: REVEAL_STAGE_MASK,
            expectedSalt: salt,
            expectedCurrentDigest: previousDigest,
            nextDigest: _deriveRevealDigest(player, salt, previousDigest)
        });
    }

    function _buildSolveStageFrame(address player) internal view returns (RouteStageFrame memory frame) {
        bytes32 previousDigest = _previewRevealDigest(player);
        bytes32 salt = _deriveSolveSalt(player);
        frame = RouteStageFrame({
            requiredMask: REVEAL_STAGE_MASK,
            nextMask: FULL_STAGE_MASK,
            expectedSalt: salt,
            expectedCurrentDigest: previousDigest,
            nextDigest: _deriveSolveDigest(player, salt, previousDigest)
        });
    }

    function _applyRouteStage(address player, bytes32 salt, RouteStageFrame memory frame) internal {
        if (
            player != challenger || _rollAppStageMask[player] != frame.requiredMask || salt != frame.expectedSalt
                || _rollAppStageDigest[player] != frame.expectedCurrentDigest
                || _routeManifestMask[player] != MANIFEST_FULL_MASK
                || _routeManifestAnchor[player] != _previewFinalManifestAnchor(player)
                || _routeWindowAnchor[player] != _previewFinalRouteWindowAnchor(player)
        ) {
            revert InvalidSolution();
        }

        _rollAppStageMask[player] = frame.nextMask;
        _rollAppStageDigest[player] = frame.nextDigest;
        if (frame.nextMask == FULL_STAGE_MASK) {
            _rollAppStatesReceived[player] = true;
        }
    }

    function _derivePrimeSalt(address player) internal view returns (bytes32) {
        return keccak256(abi.encodePacked("rollapp-prime", block.chainid, address(this), player));
    }

    function _deriveCacheSalt(address player) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked("rollapp-cache", block.chainid, address(this), _previewPrimeDigest(player), player)
        );
    }

    function _deriveArmSalt(address player) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked("rollapp-arm", block.chainid, address(this), rollApp_, _previewCacheDigest(player), player)
        );
    }

    function _deriveRevealSalt(address player) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "rollapp-reveal", block.chainid, address(this), sequencer_, _previewArmDigest(player), player
            )
        );
    }

    function _deriveSolveSalt(address player) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked("rollapp-solve", block.chainid, address(this), rollApp_, _previewRevealDigest(player), player)
        );
    }

    function _previewPrimeDigest(address player) internal view returns (bytes32) {
        return _derivePrimeDigest(player, _derivePrimeSalt(player));
    }

    function _previewCacheDigest(address player) internal view returns (bytes32) {
        return _deriveCacheDigest(player, _deriveCacheSalt(player), _previewPrimeDigest(player));
    }

    function _previewArmDigest(address player) internal view returns (bytes32) {
        return _deriveArmDigest(player, _deriveArmSalt(player), _previewCacheDigest(player));
    }

    function _previewRevealDigest(address player) internal view returns (bytes32) {
        return _deriveRevealDigest(player, _deriveRevealSalt(player), _previewArmDigest(player));
    }

    function _derivePrimeDigest(address player, bytes32 salt) internal view returns (bytes32) {
        return keccak256(abi.encodePacked("rollapp-prime-digest", salt, block.chainid, address(this), player));
    }

    function _previewSolveDigest(address player) internal view returns (bytes32) {
        return _deriveSolveDigest(player, _deriveSolveSalt(player), _previewRevealDigest(player));
    }

    function _previewStateCommitmentRoot(address player) internal view returns (bytes32 root) {
        bytes32[] memory leaves = new bytes32[](STATE_COUNT);
        for (uint256 i = 0; i < STATE_COUNT; ++i) {
            leaves[i] =
                keccak256(abi.encodePacked(ISequencer(sequencer_).compressStateCommitments(_buildRoutedState(player, i))));
        }
        root = getRoot(leaves);
    }

    function _buildRoutedState(address player, uint256 index)
        internal
        view
        returns (IStateStorage.State memory state)
    {
        state = createState(player, index);
        state = _swapSelector(state, _selectorForIndex(index));
    }

    function _selectorForIndex(uint256 index) internal view returns (bytes4 selector) {
        if (index == PRIME_LEAF_INDEX) {
            return this.primeRollAppData.selector;
        }
        if (index == CACHE_LEAF_INDEX) {
            return this.cacheRollAppData.selector;
        }
        if (index == ARM_LEAF_INDEX) {
            return this.armRollAppData.selector;
        }
        if (index == REVEAL_LEAF_INDEX) {
            return this.revealRollAppData.selector;
        }
        return this.recvRollAppData.selector;
    }

    function _swapSelector(IStateStorage.State memory state, bytes4 selector)
        internal
        pure
        returns (IStateStorage.State memory)
    {
        bytes memory updated = new bytes(state._data.length);
        updated[0] = selector[0];
        updated[1] = selector[1];
        updated[2] = selector[2];
        updated[3] = selector[3];
        for (uint256 i = 4; i < state._data.length; ++i) {
            updated[i] = state._data[i];
        }
        state._data = updated;
        return state;
    }

    function _activeManifestLearner() internal view returns (address player) {
        player = tx.origin;
        if (!initialized || player != challenger) {
            revert InvalidSolution();
        }
    }

    function _advanceManifest(
        address player,
        uint8 requiredMask,
        uint8 nextMask,
        bytes32 note,
        bytes32 routeDigest
    ) internal returns (bytes32 anchor) {
        if (_routeManifestMask[player] != requiredMask || _rollAppStageMask[player] != 0) {
            revert InvalidSolution();
        }

        bytes32 previousAnchor = _routeManifestAnchor[player];
        anchor = _deriveManifestAnchor(player, previousAnchor, requiredMask, nextMask, note, routeDigest);
        _routeManifestMask[player] = nextMask;
        _routeManifestAnchor[player] = anchor;

        emit RouteManifestBound(player, nextMask, anchor);
    }

    function _deriveManifestAnchor(
        address player,
        bytes32 previousAnchor,
        uint8 requiredMask,
        uint8 nextMask,
        bytes32 note,
        bytes32 routeDigest
    ) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "rollapp-manifest-anchor",
                block.chainid,
                address(this),
                player,
                requiredMask,
                nextMask,
                previousAnchor,
                note,
                routeDigest
            )
        );
    }

    function _deriveRouteWindowStageDigest(address player, bytes32 note) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "rollapp-route-window-stage",
                block.chainid,
                address(this),
                player,
                _previewFinalManifestAnchor(player),
                _previewStateCommitmentRoot(player),
                note
            )
        );
    }

    function _deriveRouteWindowAnchor(address player, bytes32 note) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "rollapp-route-window-anchor",
                block.chainid,
                address(this),
                player,
                _routeWindowStageDigest[player],
                _previewSolveDigest(player),
                _previewStateCommitmentRoot(player),
                note
            )
        );
    }

    function _previewPrimeManifestNote(address player) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "rollapp-manifest-prime",
                block.chainid,
                address(this),
                player,
                _derivePrimeSalt(player),
                _previewPrimeDigest(player)
            )
        );
    }

    function _previewCacheManifestNote(address player) internal view returns (bytes32) {
        bytes32 primeAnchor =
            _deriveManifestAnchor(player, bytes32(0), 0, MANIFEST_PRIME_MASK, _previewPrimeManifestNote(player), _previewPrimeDigest(player));
        return keccak256(
            abi.encodePacked(
                "rollapp-manifest-cache",
                block.chainid,
                address(this),
                player,
                primeAnchor,
                _previewCacheDigest(player)
            )
        );
    }

    function _previewArmManifestNote(address player) internal view returns (bytes32) {
        bytes32 cacheAnchor = _previewCacheManifestAnchor(player);
        return keccak256(
            abi.encodePacked(
                "rollapp-manifest-arm",
                block.chainid,
                address(this),
                player,
                cacheAnchor,
                _previewArmDigest(player)
            )
        );
    }

    function _previewRevealManifestNote(address player) internal view returns (bytes32) {
        bytes32 armAnchor = _previewArmManifestAnchor(player);
        return keccak256(
            abi.encodePacked(
                "rollapp-manifest-reveal",
                block.chainid,
                address(this),
                player,
                armAnchor,
                _previewRevealDigest(player)
            )
        );
    }

    function _previewSolveManifestNote(address player) internal view returns (bytes32) {
        bytes32 revealAnchor = _previewRevealManifestAnchor(player);
        return keccak256(
            abi.encodePacked(
                "rollapp-manifest-solve",
                block.chainid,
                address(this),
                player,
                revealAnchor,
                _previewSolveDigest(player)
            )
        );
    }

    function _previewRouteWindowStageNote(address player) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "rollapp-route-window-stage-note",
                block.chainid,
                address(this),
                player,
                _previewFinalManifestAnchor(player),
                _previewStateCommitmentRoot(player),
                rollApp_,
                sequencer_
            )
        );
    }

    function _previewRouteWindowSealNote(address player) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "rollapp-route-window-seal-note",
                block.chainid,
                address(this),
                player,
                _deriveRouteWindowStageDigest(player, _previewRouteWindowStageNote(player)),
                _previewSolveDigest(player),
                _previewStateCommitmentRoot(player)
            )
        );
    }

    function _previewCacheManifestAnchor(address player) internal view returns (bytes32) {
        bytes32 primeAnchor =
            _deriveManifestAnchor(player, bytes32(0), 0, MANIFEST_PRIME_MASK, _previewPrimeManifestNote(player), _previewPrimeDigest(player));
        return _deriveManifestAnchor(
            player,
            primeAnchor,
            MANIFEST_PRIME_MASK,
            MANIFEST_CACHE_MASK,
            _previewCacheManifestNote(player),
            _previewCacheDigest(player)
        );
    }

    function _previewArmManifestAnchor(address player) internal view returns (bytes32) {
        bytes32 cacheAnchor = _previewCacheManifestAnchor(player);
        return _deriveManifestAnchor(
            player,
            cacheAnchor,
            MANIFEST_CACHE_MASK,
            MANIFEST_ARM_MASK,
            _previewArmManifestNote(player),
            _previewArmDigest(player)
        );
    }

    function _previewRevealManifestAnchor(address player) internal view returns (bytes32) {
        bytes32 armAnchor = _previewArmManifestAnchor(player);
        return _deriveManifestAnchor(
            player,
            armAnchor,
            MANIFEST_ARM_MASK,
            MANIFEST_REVEAL_MASK,
            _previewRevealManifestNote(player),
            _previewRevealDigest(player)
        );
    }

    function _previewFinalManifestAnchor(address player) internal view returns (bytes32) {
        bytes32 revealAnchor = _previewRevealManifestAnchor(player);
        return _deriveManifestAnchor(
            player,
            revealAnchor,
            MANIFEST_REVEAL_MASK,
            MANIFEST_FULL_MASK,
            _previewSolveManifestNote(player),
            _previewSolveDigest(player)
        );
    }

    function _previewFinalRouteWindowAnchor(address player) internal view returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "rollapp-route-window-anchor",
                block.chainid,
                address(this),
                player,
                _deriveRouteWindowStageDigest(player, _previewRouteWindowStageNote(player)),
                _previewSolveDigest(player),
                _previewStateCommitmentRoot(player),
                _previewRouteWindowSealNote(player)
            )
        );
    }

    function _deriveCacheDigest(address player, bytes32 salt, bytes32 previousDigest)
        internal
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encodePacked("rollapp-cache-digest", salt, previousDigest, block.chainid, address(this), player)
        );
    }

    function _deriveArmDigest(address player, bytes32 salt, bytes32 previousDigest)
        internal
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encodePacked("rollapp-arm-digest", salt, previousDigest, address(this), rollApp_, player)
        );
    }

    function _deriveRevealDigest(address player, bytes32 salt, bytes32 previousDigest)
        internal
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encodePacked("rollapp-reveal-digest", salt, previousDigest, address(this), sequencer_, player)
        );
    }

    function _deriveSolveDigest(address player, bytes32 salt, bytes32 previousDigest)
        internal
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encodePacked("rollapp-solve-digest", salt, previousDigest, address(this), rollApp_, player)
        );
    }

    function _invertFormattedData(bytes memory executedData)
        internal
        pure
        returns (bytes memory rawData)
    {
        rawData = bytes.concat(executedData);
        for (uint256 i = 4; i < rawData.length; ++i) {
            rawData[i] = bytes1(uint8(rawData[i]) ^ uint8(i));
        }
    }
}

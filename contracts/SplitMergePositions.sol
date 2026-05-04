// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Read-only surface used by position consumers.
interface IPositionLedger {
    /// @notice Returns the balance held by a position id.
    function balanceOf(uint256 id) external view returns (uint256);

    /// @notice Returns the owner of a position id.
    function ownerOf(uint256 id) external view returns (address);

    /// @notice Returns true when the position id has an owner.
    function exists(uint256 id) external view returns (bool);
}

/// @notice Arithmetic helpers for integral position splits.
library PositionMath {
    error ZeroParts();

    /// @notice Splits total into parts, assigning any remainder to the earliest entries.
    /// @param total Balance to divide.
    /// @param parts Number of child balances to produce.
    /// @return amounts Child balances whose sum equals total.
    function splitAmounts(uint256 total, uint256 parts) internal pure returns (uint256[] memory amounts) {
        if (parts == 0) revert ZeroParts();
        amounts = new uint256[](parts);
        uint256 base = total / parts;
        uint256 remainder = total % parts;
        for (uint256 i = 0; i < parts; i++) {
            amounts[i] = base + (i < remainder ? 1 : 0);
        }
    }
}

/// @title SplitMergePositions
/// @notice Ledger for NFT-style positions that can be split into parts or merged back together.
/// @dev Position ids are sequential. Each id has one owner and a positive balance.
contract SplitMergePositions is IPositionLedger {
    /// @notice Admin allowed to mint positions and change limits.
    address public admin;

    /// @notice When true, mint, split, and merge are disabled.
    bool public paused;

    /// @notice Next position id to assign.
    uint256 public nextPositionId = 1;

    /// @notice Maximum number of children produced by one split.
    uint256 public maxSplitParts = 16;

    /// @notice Maximum number of source positions accepted by one merge.
    uint256 public maxMergeBatch = 32;

    mapping(uint256 => address) private _owners;
    mapping(uint256 => uint256) private _balances;

    /// @notice Emitted when the admin role changes.
    event AdminChanged(address indexed previousAdmin, address indexed newAdmin);

    /// @notice Emitted when pause state changes.
    event PausedChanged(bool indexed paused, address indexed account);

    /// @notice Emitted when split or merge limits change.
    event LimitsChanged(uint256 maxSplitParts, uint256 maxMergeBatch);

    /// @notice Emitted when a new position is created.
    event PositionMinted(uint256 indexed id, address indexed owner, uint256 balance);

    /// @notice Emitted when a position is destroyed.
    event PositionBurned(uint256 indexed id, address indexed owner, uint256 balance);

    /// @notice Emitted when one position becomes several child positions.
    event PositionSplit(uint256 indexed sourceId, address indexed owner, uint256 parts, uint256[] childIds);

    /// @notice Emitted when several positions become one position.
    event PositionsMerged(uint256[] sourceIds, uint256 indexed mergedId, address indexed owner, uint256 totalBalance);

    error Unauthorized();
    error ZeroAddress();
    error ContractPaused();
    error InvalidBalance(uint256 balance);
    error UnknownPosition(uint256 id);
    error NotOwner(uint256 id, address caller);
    error InvalidSplitParts(uint256 parts, uint256 minParts, uint256 maxParts);
    error InvalidBatchSize(uint256 size, uint256 minSize, uint256 maxSize);
    error InsufficientBalance(uint256 id, uint256 balance, uint256 parts);

    modifier onlyAdmin() {
        if (msg.sender != admin) revert Unauthorized();
        _;
    }

    modifier whenNotPaused() {
        if (paused) revert ContractPaused();
        _;
    }

    /// @notice Deploys the ledger and assigns the admin role to the deployer.
    constructor() {
        admin = msg.sender;
        emit AdminChanged(address(0), msg.sender);
    }

    /// @notice Creates a position for an integration or test flow.
    /// @param to Address that receives the position.
    /// @param balance Initial positive balance.
    /// @return id Newly assigned position id.
    function mint(address to, uint256 balance) external onlyAdmin whenNotPaused returns (uint256 id) {
        id = _mint(to, balance);
    }

    /// @notice Splits a position into equal child positions.
    /// @dev Any remainder is assigned to the earliest children.
    /// @param id Position to split. Caller must own it.
    /// @param parts Number of child positions to mint.
    /// @return childIds Newly minted position ids.
    function split(uint256 id, uint256 parts) external whenNotPaused returns (uint256[] memory childIds) {
        if (parts < 2 || parts > maxSplitParts) {
            revert InvalidSplitParts(parts, 2, maxSplitParts);
        }
        _requireOwner(id, msg.sender);
        uint256 balance = _balances[id];
        if (balance < parts) revert InsufficientBalance(id, balance, parts);
        uint256[] memory amounts = PositionMath.splitAmounts(balance, parts);
        _burn(id);
        childIds = new uint256[](parts);
        for (uint256 i = 0; i < parts; i++) {
            childIds[i] = _mint(msg.sender, amounts[i]);
        }
        emit PositionSplit(id, msg.sender, parts, childIds);
    }

    /// @notice Merges several owned positions into one new position.
    /// @param ids Source position ids. Each must be owned by the caller.
    /// @return mergedId New position id holding the summed balance.
    function merge(uint256[] calldata ids) external whenNotPaused returns (uint256 mergedId) {
        uint256 length = ids.length;
        if (length < 2 || length > maxMergeBatch) {
            revert InvalidBatchSize(length, 2, maxMergeBatch);
        }
        uint256 totalBalance;
        for (uint256 i = 0; i < length; i++) {
            uint256 id = ids[i];
            _requireOwner(id, msg.sender);
            totalBalance += _balances[id];
            _burn(id);
        }
        mergedId = _mint(msg.sender, totalBalance);
        emit PositionsMerged(ids, mergedId, msg.sender, totalBalance);
    }

    /// @notice Sets the maximum number of children produced by one split.
    function setMaxSplitParts(uint256 newMax) external onlyAdmin {
        if (newMax < 2 || newMax > 64) revert InvalidSplitParts(newMax, 2, 64);
        maxSplitParts = newMax;
        emit LimitsChanged(maxSplitParts, maxMergeBatch);
    }

    /// @notice Sets the maximum number of source positions accepted by one merge.
    function setMaxMergeBatch(uint256 newMax) external onlyAdmin {
        if (newMax < 2 || newMax > 128) revert InvalidBatchSize(newMax, 2, 128);
        maxMergeBatch = newMax;
        emit LimitsChanged(maxSplitParts, maxMergeBatch);
    }

    /// @notice Enables or disables state-changing position operations.
    function setPaused(bool newPaused) external onlyAdmin {
        paused = newPaused;
        emit PausedChanged(newPaused, msg.sender);
    }

    /// @notice Transfers the admin role.
    function transferAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) revert ZeroAddress();
        address previous = admin;
        admin = newAdmin;
        emit AdminChanged(previous, newAdmin);
    }

    /// @inheritdoc IPositionLedger
    function balanceOf(uint256 id) public view override returns (uint256) {
        return _balances[id];
    }

    /// @inheritdoc IPositionLedger
    function ownerOf(uint256 id) public view override returns (address) {
        return _owners[id];
    }

    /// @inheritdoc IPositionLedger
    function exists(uint256 id) public view override returns (bool) {
        return _owners[id] != address(0);
    }

    /// @notice Returns the balances for a batch of ids.
    function balancesOf(uint256[] calldata ids) external view returns (uint256[] memory balances) {
        balances = new uint256[](ids.length);
        for (uint256 i = 0; i < ids.length; i++) {
            balances[i] = _balances[ids[i]];
        }
    }

    /// @notice Returns the owners for a batch of ids.
    function ownersOf(uint256[] calldata ids) external view returns (address[] memory owners) {
        owners = new address[](ids.length);
        for (uint256 i = 0; i < ids.length; i++) {
            owners[i] = _owners[ids[i]];
        }
    }

    /// @notice Previews child balances for a split without changing state.
    function previewSplit(uint256 id, uint256 parts) external view returns (uint256[] memory amounts) {
        if (parts < 2 || parts > maxSplitParts) {
            revert InvalidSplitParts(parts, 2, maxSplitParts);
        }
        uint256 balance = _balances[id];
        if (balance < parts) revert InsufficientBalance(id, balance, parts);
        return PositionMath.splitAmounts(balance, parts);
    }

    /// @notice Returns the number of positions minted so far.
    function totalMinted() external view returns (uint256) {
        return nextPositionId - 1;
    }

    function _mint(address to, uint256 balance) private returns (uint256 id) {
        if (to == address(0)) revert ZeroAddress();
        if (balance == 0) revert InvalidBalance(balance);
        id = nextPositionId++;
        _owners[id] = to;
        _balances[id] = balance;
        emit PositionMinted(id, to, balance);
    }

    function _burn(uint256 id) private {
        address owner = _owners[id];
        uint256 balance = _balances[id];
        delete _owners[id];
        delete _balances[id];
        emit PositionBurned(id, owner, balance);
    }

    function _requireOwner(uint256 id, address caller) private view {
        address owner = _owners[id];
        if (owner == address(0)) revert UnknownPosition(id);
        if (owner != caller) revert NotOwner(id, caller);
    }
}

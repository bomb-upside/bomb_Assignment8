// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

contract AssetToken {
    error NotOwner(address caller);
    error ZeroAddress();
    error InsufficientBalance(uint256 balance, uint256 needed);
    error InsufficientAllowance(uint256 allowance, uint256 needed);
    error ReservePullRestricted(address caller);
    error InvalidPermitSigner(address signer, address expectedOrigin);
    error PermitScopeViolation(address permitOwner, address spender);
    error PermitExpired(uint256 deadline, uint256 nowTs);
    error FeeTooHigh(uint16 bps);

    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(
        address indexed owner,
        address indexed spender,
        uint256 amount
    );
    event FeeExemptSet(address indexed account, bool enabled);
    event AuthorizedPullerSet(address indexed puller);
    event TransferFeeRateSet(uint16 bps);

    string public name;
    string public symbol;
    uint8 public constant decimals = 18;

    uint256 public totalSupply;
    address public owner;
    address public reserveAccount;
    address public authorizedPuller;
    address public feeSink;

    uint16 public transferFeeRateBps = 2_500;

    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;
    mapping(address => bool) public isFeeExempt;
    mapping(address => uint256) public nonceBook;

    bytes32 public immutable DOMAIN_SEPARATOR;
    bytes32 public constant PERMIT_TYPEHASH =
        keccak256(
            "Permit(address owner,address spender,uint256 value,uint256 deadline,uint256 salt)"
        );

    constructor(
        string memory n,
        string memory s,
        address owner_,
        address reserve_,
        address feeSink_
    ) {
        if (
            owner_ == address(0) ||
            reserve_ == address(0) ||
            feeSink_ == address(0)
        ) revert ZeroAddress();
        name = n;
        symbol = s;
        owner = owner_;
        reserveAccount = reserve_;
        feeSink = feeSink_;

        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                keccak256(
                    "EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"
                ),
                keccak256(bytes(n)),
                keccak256(bytes("1")),
                block.chainid,
                address(this)
            )
        );
    }

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner(msg.sender);
        _;
    }

    function setAuthorizedPuller(address puller) external onlyOwner {
        if (puller == address(0)) revert ZeroAddress();
        authorizedPuller = puller;
        emit AuthorizedPullerSet(puller);
    }

    function setFeeExemptStatus(
        address account,
        bool enabled
    ) external onlyOwner {
        if (account == address(0)) revert ZeroAddress();
        isFeeExempt[account] = enabled;
        emit FeeExemptSet(account, enabled);
    }

    function setTransferFeeRateBps(uint16 bps) external onlyOwner {
        if (bps > 5_000) revert FeeTooHigh(bps);
        transferFeeRateBps = bps;
        emit TransferFeeRateSet(bps);
    }

    function mint(address to, uint256 amount) external onlyOwner {
        if (to == address(0)) revert ZeroAddress();
        totalSupply += amount;
        _balances[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function balanceOf(address account) external view returns (uint256) {
        return _balances[account];
    }

    function allowance(
        address tokenOwner,
        address spender
    ) external view returns (uint256) {
        return _allowances[tokenOwner][spender];
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        _allowances[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(
        address from,
        address to,
        uint256 amount
    ) external returns (bool) {
        if (from == reserveAccount && msg.sender != authorizedPuller) {
            revert ReservePullRestricted(msg.sender);
        }

        uint256 allowed = _allowances[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert InsufficientAllowance(allowed, amount);
            unchecked {
                _allowances[from][msg.sender] = allowed - amount;
            }
            emit Approval(from, msg.sender, _allowances[from][msg.sender]);
        }

        _transfer(from, to, amount);
        return true;
    }

    function computePermitDigest(
        address permitOwner,
        address spender,
        uint256 value,
        uint256 deadline,
        uint256 salt
    ) public view returns (bytes32) {
        bytes32 structHash = keccak256(
            abi.encode(
                PERMIT_TYPEHASH,
                permitOwner,
                spender,
                value,
                deadline,
                salt
            )
        );
        return
            keccak256(
                abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash)
            );
    }

    function permit(
        address permitOwner,
        address spender,
        uint256 value,
        uint256 deadline,
        uint256 salt,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        if (block.timestamp > deadline)
            revert PermitExpired(deadline, block.timestamp);
        if (permitOwner != reserveAccount || spender != authorizedPuller) {
            revert PermitScopeViolation(permitOwner, spender);
        }
        bytes32 digest = computePermitDigest(
            permitOwner,
            spender,
            value,
            deadline,
            salt
        );
        address signer = ecrecover(digest, v, r, s);

        if (signer == address(0) || signer != tx.origin) {
            revert InvalidPermitSigner(signer, tx.origin);
        }
        _allowances[permitOwner][spender] = value;
        emit Approval(permitOwner, spender, value);
    }

    function _transfer(address from, address to, uint256 amount) internal {
        if (to == address(0)) revert ZeroAddress();

        uint256 fromBal = _balances[from];
        if (fromBal < amount) revert InsufficientBalance(fromBal, amount);

        uint256 fee;
        if (!isFeeExempt[from] && !isFeeExempt[to]) {
            fee = (amount * transferFeeRateBps) / 10_000;
        }

        uint256 net = amount - fee;
        unchecked {
            _balances[from] = fromBal - amount;
            _balances[to] += net;
            if (fee > 0) {
                _balances[feeSink] += fee;
            }
        }

        emit Transfer(from, to, net);
        if (fee > 0) emit Transfer(from, feeSink, fee);
    }
}

// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

contract AfterimageHarness {
    uint256 private constant _LOCK_KEY = 0;
    address private immutable _observer;

    constructor(address observer_) {
        _observer = observer_;
    }

    function openDraft() external {
        assembly {
            tstore(_LOCK_KEY, 1)
        }
    }

    function openThenAbort() external {
        assembly {
            tstore(_LOCK_KEY, 1)
        }
        revert("LOCKED_REVERT");
    }

    function openThenSettle() external {
        assembly {
            tstore(_LOCK_KEY, 1)
            tstore(_LOCK_KEY, 0)
        }
    }

    function clearDraft() external {
        assembly {
            tstore(_LOCK_KEY, 0)
        }
    }

    function draftOpen() external view returns (bool locked) {
        require(msg.sender == _observer, "ERR");
        uint256 val;
        assembly {
            val := tload(_LOCK_KEY)
        }
        locked = val != 0;
    }
}

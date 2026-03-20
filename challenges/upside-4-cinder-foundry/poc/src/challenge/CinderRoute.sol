// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

abstract contract CinderRoute {
    error LearnerOriginOnly(address expected, address actual);
    error ContractOperatorOnly();
    error OperatorMismatch(address expected, address actual);

    address public immutable learner;
    address public operator;

    constructor(address learner_) {
        learner = learner_;
    }

    modifier learnerOriginOnly() {
        if (tx.origin != learner) revert LearnerOriginOnly(learner, tx.origin);
        _;
    }

    function _bindOperator() internal {
        if (msg.sender == tx.origin || msg.sender.code.length == 0) revert ContractOperatorOnly();
        if (operator == address(0)) {
            operator = msg.sender;
            return;
        }
        if (operator != msg.sender) revert OperatorMismatch(operator, msg.sender);
    }
}

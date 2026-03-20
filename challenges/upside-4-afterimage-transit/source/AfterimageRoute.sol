// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

contract AfterimageRoute {
    error Accessgrant();
    error LearnerOriginOnly(address expected, address actual);

    address public learner;
    bool internal routeInitialized;

    modifier learnerRouteOnly() {
        _learnerRouteOnly();
        _;
    }

    function _initializeRoute(address learner_) internal {
        if (routeInitialized) revert Accessgrant();
        learner = learner_;
        routeInitialized = true;
    }

    function _learnerRouteOnly() internal view {
        if (!routeInitialized) revert Accessgrant();
        if (tx.origin != learner) revert LearnerOriginOnly(learner, tx.origin);
        if (msg.sender == tx.origin || msg.sender.code.length == 0) revert Accessgrant();
    }
}


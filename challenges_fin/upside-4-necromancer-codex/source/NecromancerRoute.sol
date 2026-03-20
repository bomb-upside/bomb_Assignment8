// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

abstract contract NecromancerRoute {
    error Accessgrant();
    error LearnerOriginOnly(address expected, address actual);
    error RouteAlreadyInitialized();

    address public learner;
    bool internal routeInitialized;

    function _initializeRoute(address learner_) internal {
        if (routeInitialized) revert RouteAlreadyInitialized();
        learner = learner_;
        routeInitialized = true;
    }

    modifier learnerRouteOnly() {
        if (!routeInitialized) revert Accessgrant();
        if (tx.origin != learner) revert LearnerOriginOnly(learner, tx.origin);
        if (msg.sender == tx.origin || msg.sender.code.length == 0) revert Accessgrant();
        _;
    }
}

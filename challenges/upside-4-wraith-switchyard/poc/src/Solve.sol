// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IChallengeLike {
    function register() external;
    function components() external view returns (address kernel, address survey, address logic, address proxy, address gate);
    function solve() external returns (address learner, bool solved, bytes32 problemHash);
    function isSolved() external view returns (bool);
}

interface IKernel {
    function seed() external view returns (bytes32);
    function helper() external view returns (address);
    function auditDigest() external view returns (bytes32);
    function staticDigest() external view returns (bytes32);
    function pulseDigest() external view returns (bytes32);
    function stateKey() external view returns (bytes32);

    function auditCall(bytes32 note, bytes32 memo) external returns (bytes32 digest);
    function guardStatic(bytes32 memo) external returns (bytes32 digest);
    function pulseDelegate(bytes32 memo) external returns (bytes32 digest);
    function settleKernel(bytes32 memo) external returns (bytes32 digest);
}

interface ISurvey {
    function seed() external view returns (bytes32);
    function learner() external view returns (address);
    function surveyTrace() external view returns (bytes32);
    function surveyDigest() external view returns (bytes32);
    function dispatchDigest() external view returns (bytes32);
    function dispatchMask() external view returns (uint8);

    function survey(uint8 slot) external returns (bytes32 digest, bytes memory ret);
    function sealSurvey(bytes32 memo) external returns (bytes32 digest);
    function stageSilent(bytes32 memo) external;
    function commitSilent(bytes32 ticket) external returns (bytes memory out);
    function stagePrecompile(bytes32 memo) external;
    function commitPrecompile(bytes32 ticket) external returns (bytes memory out);
    function stageLive(bytes32 memo) external;
    function commitLive(bytes32 ticket) external returns (bytes memory out);
}

interface IContextLogic {
    function choiceWindow() external view returns (uint256);
    function armedDigest() external view returns (bytes32);
    function stageTicket() external view returns (bytes32);
    function contextDigest() external view returns (bytes32);

    function stageContext(bytes32 salt) external;
    function bindContext(bytes32 memo) external;
    function armContext(bytes32 memo) external;
    function writeContext(uint256 choice, bytes32 memo) external;
}

interface IContextProxy {
    function choiceWindow() external view returns (uint256);
    function armedDigest() external view returns (bytes32);
    function stageTicket() external view returns (bytes32);
    function contextDigest() external view returns (bytes32);

    function mirrorStage(bytes32 salt) external;
    function mirrorBind(bytes32 memo) external;
    function mirrorArm(bytes32 memo) external;
    function mirrorWrite(uint256 choice, bytes32 memo) external;
}

interface IGate {
    function openDigest() external view returns (bytes32);
    function windowMarker() external view returns (bytes32);
    function stagedCursor() external view returns (bytes32);
    function windowDigest() external view returns (bytes32);

    function openWindow(bytes32 lens) external returns (bytes32 digest, bytes32 maskedMarker);
    function bindCourier(address predictedCourier, bytes32 memo) external;
    function stageCursor(bytes32 cursor, bytes32 memo) external;
    function sealWindow(bytes32 memo) external returns (bytes32 digest);
}

contract WraithCourier {
    constructor(address gate, bytes32 maskedMarker, bytes32 cursor) {
        bytes32 seal = keccak256(abi.encodePacked(cursor, address(this), maskedMarker));
        // finalizeWindow(bytes32,bytes32)
        (bool ok, bytes memory ret) = gate.call(abi.encodeWithSignature("finalizeWindow(bytes32,bytes32)", seal, cursor));
        if (!ok) {
            assembly {
                revert(add(ret, 0x20), mload(ret))
            }
        }
    }
}

contract WraithExploit {
    function execute(IChallengeLike challenge) external {
        // Best-effort register. If already registered for this learner, continue.
        try challenge.register() {} catch {}

        (address kernelAddr, address surveyAddr, address logicAddr, address proxyAddr, address gateAddr) = challenge.components();
        require(kernelAddr != address(0), "kernel=0");
        require(surveyAddr != address(0), "survey=0");
        require(logicAddr != address(0), "logic=0");
        require(proxyAddr != address(0), "proxy=0");
        require(gateAddr != address(0), "gate=0");

        IKernel kernel = IKernel(kernelAddr);
        ISurvey survey = ISurvey(surveyAddr);
        IContextLogic logic = IContextLogic(logicAddr);
        IContextProxy proxy = IContextProxy(proxyAddr);
        IGate gate = IGate(gateAddr);

        _runKernel(kernel);
        _runSurvey(kernel, survey);
        _runContext(kernel, survey, logic, proxy);
        _runGate(survey, proxy, gate);
        _settleAndSolve(challenge, kernel, survey, logic, proxy, gate);

        require(challenge.isSolved(), "not solved");
    }

    function _runKernel(IKernel kernel) internal {
        bytes32 seed = kernel.seed();
        address helper = kernel.helper();

        bytes32 note = keccak256(abi.encodePacked(seed, address(this), address(kernel), "WRAITH_AUDIT"));
        bytes32 memo1 = keccak256(abi.encodePacked(note, helper, address(this), address(kernel), uint256(0x11)));
        kernel.auditCall(note, memo1);

        bytes32 auditDigest = kernel.auditDigest();
        bytes32 probeRight = bytes32(uint256(0x21));
        bytes32 expectedProbe = keccak256(abi.encodePacked(auditDigest, probeRight, address(kernel), helper, uint256(0x22)));
        bytes32 memo2 = keccak256(abi.encodePacked(auditDigest, expectedProbe, address(this), address(this), uint256(0x23)));
        kernel.guardStatic(memo2);

        bytes32 staticDigest = kernel.staticDigest();
        bytes32 pulseInput = keccak256(abi.encodePacked(auditDigest, staticDigest, address(this), tx.origin, uint256(0x31)));
        bytes32 delegateSeed = keccak256(abi.encodePacked(pulseInput, address(this), helper, uint256(0x32)));
        bytes32 memo3 = keccak256(abi.encodePacked(delegateSeed, pulseInput, address(this), address(this), uint256(0x33)));
        kernel.pulseDelegate(memo3);
    }

    function _runSurvey(IKernel kernel, ISurvey survey) internal {
        (bytes32 d0,) = survey.survey(0);
        (bytes32 d1,) = survey.survey(1);
        (bytes32 d2,) = survey.survey(2);
        bytes32 trace = survey.surveyTrace();

        bytes32 sealMemo = keccak256(
            abi.encodePacked(kernel.pulseDigest(), d0, d1, d2, trace, address(this), uint256(0x11))
        );
        survey.sealSurvey(sealMemo);

        _dispatchOp(survey, kernel, 0);
        _dispatchOp(survey, kernel, 1);
        _dispatchOp(survey, kernel, 2);
    }

    function _dispatchOp(ISurvey survey, IKernel kernel, uint8 op) internal {
        bytes32 stageMemo = keccak256(
            abi.encodePacked(
                survey.surveyDigest(),
                kernel.pulseDigest(),
                survey.dispatchDigest(),
                survey.dispatchMask(),
                op,
                address(this),
                uint256(0x31)
            )
        );

        if (op == 0) {
            survey.stageSilent(stageMemo);
        } else if (op == 1) {
            survey.stagePrecompile(stageMemo);
        } else {
            survey.stageLive(stageMemo);
        }

        bytes32 stagedTicket = keccak256(
            abi.encodePacked(stageMemo, survey.dispatchDigest(), survey.dispatchMask(), op, address(this), uint256(0x32))
        );

        bytes memory payload;
        bool mustReturnWord;
        if (op == 0) {
            payload = bytes("");
            mustReturnWord = false;
        } else if (op == 1) {
            payload = abi.encodePacked(bytes8(survey.seed()), bytes16(survey.surveyTrace()), bytes8(kernel.auditDigest()));
            mustReturnWord = false;
        } else {
            bytes32 liveTicket = keccak256(
                abi.encodePacked(survey.surveyDigest(), kernel.pulseDigest(), survey.learner(), uint256(0xA11CE))
            );
            payload = abi.encodeWithSignature("settle(bytes32)", liveTicket);
            mustReturnWord = true;
        }

        bytes32 ticket = keccak256(
            abi.encodePacked(stagedTicket, keccak256(payload), mustReturnWord, survey.dispatchDigest(), survey.surveyDigest(), uint256(0x33))
        );

        if (op == 0) {
            survey.commitSilent(ticket);
        } else if (op == 1) {
            survey.commitPrecompile(ticket);
        } else {
            survey.commitLive(ticket);
        }
    }

    function _runContext(IKernel kernel, ISurvey survey, IContextLogic logic, IContextProxy proxy) internal {
        _runDirectContext(kernel, logic);
        _runDelegateContext(kernel, survey, logic, proxy);
    }

    function _runDirectContext(IKernel kernel, IContextLogic logic) internal {
        logic.stageContext(keccak256("DIRECT"));
        bytes32 armed = logic.armedDigest();
        bytes32 ticket = logic.stageTicket();

        bytes32 bindMemo = keccak256(abi.encodePacked(ticket, kernel.pulseDigest(), address(this), uint256(0xB1)));
        logic.bindContext(bindMemo);

        bytes32 stageAfterBind = keccak256(abi.encodePacked(ticket, bindMemo, false, "bind"));
        bytes32 armMemo = keccak256(
            abi.encodePacked(stageAfterBind, armed, kernel.auditDigest(), address(this), uint256(0xA1))
        );
        logic.armContext(armMemo);

        bytes32 stageAfterArm = keccak256(abi.encodePacked(stageAfterBind, armMemo, false, "arm"));
        uint256 choice = (logic.choiceWindow() + 2) % 3;
        bytes32 writeMemo = keccak256(abi.encodePacked(stageAfterArm, armed, kernel.pulseDigest(), address(this), uint256(0x11)));
        logic.writeContext(choice, writeMemo);
    }

    function _runDelegateContext(IKernel kernel, ISurvey survey, IContextLogic logic, IContextProxy proxy) internal {
        proxy.mirrorStage(keccak256("DELEGATE"));
        bytes32 armed = proxy.armedDigest();
        bytes32 ticket = proxy.stageTicket();

        bytes32 bindMemo = keccak256(abi.encodePacked(ticket, kernel.pulseDigest(), address(this), uint256(0xB2)));
        proxy.mirrorBind(bindMemo);

        bytes32 stageAfterBind = keccak256(abi.encodePacked(ticket, bindMemo, true, "bind"));
        bytes32 armMemo = keccak256(
            abi.encodePacked(stageAfterBind, armed, survey.surveyDigest(), address(this), uint256(0xA2))
        );
        proxy.mirrorArm(armMemo);

        bytes32 stageAfterArm = keccak256(abi.encodePacked(stageAfterBind, armMemo, true, "arm"));
        bytes32 writeMemo = keccak256(
            abi.encodePacked(stageAfterArm, armed, survey.surveyDigest(), logic.contextDigest(), address(this), uint256(0x22))
        );
        proxy.mirrorWrite(proxy.choiceWindow(), writeMemo);
    }

    function _runGate(ISurvey survey, IContextProxy proxy, IGate gate) internal {
        bytes32 lens = keccak256(abi.encodePacked(address(this), tx.origin, uint256(0xC0FFEE)));
        (bytes32 openDigest, bytes32 maskedMarker) = gate.openWindow(lens);

        bytes32 salt = keccak256(abi.encodePacked(openDigest, maskedMarker, address(this), tx.origin));
        bytes32 cursor = keccak256(
            abi.encodePacked(
                openDigest,
                maskedMarker,
                survey.dispatchDigest(),
                proxy.contextDigest(),
                address(gate),
                tx.origin
            )
        );

        bytes memory initCode = abi.encodePacked(type(WraithCourier).creationCode, abi.encode(address(gate), maskedMarker, cursor));
        address predictedCourier = _predictCreate2(address(this), salt, keccak256(initCode));

        bytes32 bindMemo = keccak256(
            abi.encodePacked(
                openDigest,
                maskedMarker,
                predictedCourier,
                survey.dispatchDigest(),
                proxy.contextDigest(),
                tx.origin,
                address(this),
                "WRAITH_BIND"
            )
        );
        gate.bindCourier(predictedCourier, bindMemo);

        bytes32 cursorMemo = keccak256(
            abi.encodePacked(openDigest, maskedMarker, predictedCourier, cursor, address(this), "WRAITH_CURSOR")
        );
        gate.stageCursor(cursor, cursorMemo);

        WraithCourier courier = new WraithCourier{salt: salt}(address(gate), maskedMarker, cursor);
        require(address(courier) == predictedCourier, "courier mismatch");

        bytes32 sealMemo = keccak256(
            abi.encodePacked(
                openDigest,
                maskedMarker,
                predictedCourier,
                gate.stagedCursor(),
                survey.dispatchDigest(),
                proxy.contextDigest(),
                address(this),
                "WRAITH_SEAL"
            )
        );
        gate.sealWindow(sealMemo);
    }

    function _settleAndSolve(
        IChallengeLike challenge,
        IKernel kernel,
        ISurvey survey,
        IContextLogic logic,
        IContextProxy proxy,
        IGate gate
    ) internal {
        bytes32 settleMemo = keccak256(
            abi.encodePacked(
                kernel.pulseDigest(),
                survey.dispatchDigest(),
                logic.contextDigest(),
                proxy.contextDigest(),
                gate.windowDigest(),
                kernel.stateKey(),
                address(this),
                uint256(0x51)
            )
        );
        kernel.settleKernel(settleMemo);
        challenge.solve();
    }

    function _predictCreate2(address deployer, bytes32 salt, bytes32 initCodeHash) internal pure returns (address) {
        bytes32 h = keccak256(abi.encodePacked(bytes1(0xff), deployer, salt, initCodeHash));
        return address(uint160(uint256(h)));
    }
}

/**
 * Extension of the front end for hardware descriptions.
 *
 * This module contains all functions which are called by the other parts of the front end. It
 * should be imported as `import daiku = dmd.hdl;`, so that all calls start with `daiku`.
 *
 * The parser uses the module `dmd.hdl.syntax` instead, as it must not depend on the semantic
 * analysis.
 */

module dmd.hdl;

public import dmd.hdl.assignment : lowerAssign, lowerVoidAssign, markLocalFunction, nameVariable;
public import dmd.hdl.bits : checkIndexAssign, lowerIndex, lowerShift;
public import dmd.hdl.checker : checkLogic;
public import dmd.hdl.constants : convertConstant, convertOperands, isConvertible, setExpectedType;
public import dmd.hdl.control : checkJump, lowerIf, lowerSwitch;
public import dmd.hdl.declarations : checkAnonymous, completeClass, completeStruct;
public import dmd.hdl.enums : numberMember;
public import dmd.hdl.operators : hasBinaryOperator, lowerBinary, lowerConditional, lowerNot;
public import dmd.hdl.returns : finishFunction, lowerReturn;

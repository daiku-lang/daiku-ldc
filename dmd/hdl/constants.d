/**
 * Conversion of constants to hardware types.
 *
 * A compile-time constant is converted if a hardware type is expected. The expected type is known
 * for assignments, initializers, arguments, `return` and the operands of most operators.
 *
 * A type supports constants if it provides the static function `opHardwareConstant`. If its
 * parameter is a `long`, integers are accepted, and if it is a `bool`, `true` and `false` are
 * accepted. No other conversions of D are used in between.
 */

module dmd.hdl.constants;

import dmd.astenums;
import dmd.dinterpret;
import dmd.dscope;
import dmd.dstruct;
import dmd.dsymbol;
import dmd.errors;
import dmd.expression;
import dmd.expressionsem;
import dmd.funcsem : overloadApply;
import dmd.hdl.library;
import dmd.location;
import dmd.mtype;
import dmd.opover : search_function;
import dmd.optimize;
import dmd.tokens;
import dmd.typesem;

/**
 * Determine whether an expression can be converted.
 *
 * Params:
 *     e = the expression, after semantic analysis
 *     type = the expected type
 *     constant = set to the value of the expression
 *
 * Returns:
 * The struct which provides the conversion, or null if `e` is not a constant or can not be
 * converted to `type`.
 */
private StructDeclaration findConversion(Expression e, Type type, out Expression constant)
{
    // Other types than structs are by far the most common ones, so this has to be checked first.
    if (!type || type.ty != Tstruct || !e.type || e.isTypeExp())
        return null;
    auto source = e.type.toBasetype();
    const isTruth = source.ty == Tbool;
    if (!isTruth && (!source.isIntegral() || source.ty.isSomeChar))
        return null;

    auto sd = findOperator(type, Operator.constant);
    if (!sd || !acceptsConstant(sd, isTruth))
        return null;
    constant = e.optimize(WANTvalue).isIntegerExp();
    return constant ? sd : null;
}

/**
 * Determine which constants a type accepts.
 *
 * Params:
 *     sd = a struct which provides `opHardwareConstant`
 *     isTruth = true for `true` and `false`, and false for integers
 */
private bool acceptsConstant(StructDeclaration sd, bool isTruth)
{
    auto hook = search_function(sd, toIdentifier(Operator.constant));
    return overloadApply(hook, (Dsymbol s) {
        auto fd = s.isFuncDeclaration();
        auto tf = fd ? fd.type.isTypeFunction() : null;
        if (!tf || tf.parameterList.length == 0)
            return 0;
        auto parameter = tf.parameterList[0].type.toBasetype();
        return parameter.isIntegral() && (parameter.ty == Tbool) == isTruth ? 1 : 0;
    }) != 0;
}

/// Returns: Whether `convertConstant` converts an expression.
bool isConvertible(Expression e, Type type)
{
    Expression constant;
    return findConversion(e, type, constant) !is null;
}

/**
 * Convert a constant to a hardware type.
 *
 * The constant `c` becomes `T.opHardwareConstant(c)`. This function is called at run time, as
 * hardware values depend on the context in which they are created. If the type also provides
 * `opHardwareConstantCheck`, it is evaluated at compile time to report unsuitable constants.
 *
 * Params:
 *     e = the expression, after semantic analysis
 *     type = the expected type
 *     sc = the current scope
 *
 * Returns:
 * The analyzed result, or `e` if it does not have to be converted.
 */
Expression convertConstant(Expression e, Type type, Scope* sc)
{
    Expression constant;
    auto sd = findConversion(e, type, constant);
    if (!sd)
        return e;
    if (!checkConstant(e.loc, constant, sd, sc))
        return ErrorExp.get();
    auto call = callMember(e.loc, new TypeExp(e.loc, sd.type), Operator.constant, constant);
    return analyzeCall(call, sc);
}

/**
 * Evaluate `T.opHardwareConstantCheck(constant)`, which returns an error message or null.
 *
 * Returns:
 * False if an error was reported. True if the constant is suitable or if there is no such function.
 */
private bool checkConstant(Loc loc, Expression constant, StructDeclaration sd, Scope* sc)
{
    if (!findOperator(sd.type, Operator.constantCheck))
        return true;
    auto call = callMember(loc, new TypeExp(loc, sd.type), Operator.constantCheck, constant);
    auto result = call.expressionSemantic(sc.startCTFE()).ctfeInterpret();
    if (result.isErrorExp())
        return false;
    // `toStringExp` would convert null to an empty text.
    auto message = result.isNullExp() ? null : result.toStringExp();
    if (!message)
        return true;
    const text = message.peekString();
    error(loc, "%.*s", cast(int) text.length, text.ptr);
    return false;
}

/**
 * Convert the constant operand of an operator to the type of the other operand.
 *
 * Params:
 *     op = the operator
 *     e1 = left operand, after semantic analysis
 *     e2 = right operand, after semantic analysis
 *     sc = the current scope
 */
void convertOperands(EXP op, ref Expression e1, ref Expression e2, Scope* sc)
{
    // The type of the other operand is not the expected type for all operators. The bits of a
    // constant can not be appended if its width is unknown, for example.
    switch (op)
    {
        case EXP.add, EXP.min, EXP.and, EXP.or, EXP.xor:
        case EXP.equal, EXP.notEqual:
        case EXP.lessThan, EXP.lessOrEqual, EXP.greaterThan, EXP.greaterOrEqual:
        case EXP.andAnd, EXP.orOr:
        case EXP.question:
            break;
        default:
            return;
    }
    if (e1.isTypeExp() || e2.isTypeExp() || !e1.type || !e2.type)
        return;
    // Qualifiers have no meaning for the value of an operand.
    e2 = convertConstant(e2, e1.type.toBasetype().mutableOf().unSharedOf(), sc);
    e1 = convertConstant(e1, e2.type.toBasetype().mutableOf().unSharedOf(), sc);
}

/**
 * Remember the expected type of `condition ? a : b`. It is needed if both operands are constants.
 */
void setExpectedType(CondExp e, Type type)
{
    if (type && type.toBasetype().ty == Tstruct)
        expectedTypes[cast(void*) e] = type.toBasetype();
}

/// Returns: The type which was set using `setExpectedType`, or null.
Type expectedType(CondExp e)
{
    auto type = cast(void*) e in expectedTypes;
    return type ? *type : null;
}

private __gshared Type[void*] expectedTypes;

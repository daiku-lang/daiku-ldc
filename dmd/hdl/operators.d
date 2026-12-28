/**
 * Lowering of operators which can not be overloaded in D.
 *
 * Comparisons, `&&`, `||` and `!` are lowered in all functions. The result can have any type, so
 * for example a comparison is not limited to `bool`.
 */

module dmd.hdl.operators;

import dmd.dscope;
import dmd.errors;
import dmd.expression;
import dmd.expressionsem;
import dmd.globals;
import dmd.hdl.constants;
import dmd.hdl.library;
import dmd.hdrgen : EXPtoString;
import dmd.location;
import dmd.mtype;
import dmd.sideeffect : extractSideEffect;
import dmd.tokens;
import dmd.typesem;

/// Returns: Whether `lowerBinary` can be used if the expression is an operand.
bool hasBinaryOperator(Expression e)
{
    return findOperator(e, Operator.binary) !is null;
}

/**
 * Lower a comparison, `&&` or `||`.
 *
 * `a < b` becomes `a.opHardwareBinary!"<"(b)`. If this is not possible, it becomes
 * `b.opHardwareBinaryRight!"<"(a)`. The operands are never swapped, as only the types know whether
 * another operator has the same meaning.
 *
 * Params:
 *     loc = location of the operator
 *     op = the operator
 *     e1 = left operand, after semantic analysis
 *     e2 = right operand, after semantic analysis
 *     sc = the current scope
 *
 * Returns:
 * The analyzed result, or null if none of the operands provides the operator.
 */
Expression lowerBinary(Loc loc, EXP op, Expression e1, Expression e2, Scope* sc)
{
    if (e1.isTypeExp() || e2.isTypeExp())
        return null;
    const isRightPossible = findOperator(e2, Operator.binaryRight) !is null;
    if (!hasBinaryOperator(e1) && !hasBinaryOperator(e2) && !isRightPossible)
        return null;
    convertOperands(op, e1, e2, sc);
    if (e1.isErrorExp() || e2.isErrorExp())
        return ErrorExp.get();
    if (isEnumMismatch(e1.type, e2.type))
    {
        // The operator is a member of the base type, so it does not know the type of the enum.
        error(loc, "`%s` can not be used for the types `%s` and `%s`", EXPtoString(op).ptr,
            e1.type.toChars(), e2.type.toChars());
        return ErrorExp.get();
    }

    auto callLeft(Expression left, Expression right)
    {
        return callOperator(loc, left, Operator.binary, toArguments(loc, EXPtoString(op)), [right],
            sc);
    }

    auto callRight(Expression left, Expression right)
    {
        return callOperator(loc, right, Operator.binaryRight, toArguments(loc, EXPtoString(op)),
            [left], sc);
    }

    // Only the types matter, so the operands do not have to be analyzed twice.
    bool isAccepted(scope Expression delegate(Expression, Expression) call)
    {
        const errors = global.startGagging();
        auto result = call(e1.type.defaultInitLiteral(loc), e2.type.defaultInitLiteral(loc));
        return !global.endGagging(errors) && !result.isErrorExp();
    }

    bool isRight = !hasBinaryOperator(e1);
    if (isRight && !isRightPossible)
        return null;
    if (!isRight && isRightPossible && !isSameType(e1.type, e2.type))
        isRight = !isAccepted(&callLeft) && isAccepted(&callRight);
    if (!isRight)
        return callLeft(e1, e2);

    // The left operand is an argument, but still has to be evaluated first.
    Expression evaluation;
    e1 = extractSideEffect(sc, "__left", evaluation, e1);
    auto result = callRight(e1, e2);
    return result.isErrorExp() ? result : Expression.combine(evaluation, result);
}

/// Returns: Whether two types are equal, except for qualifiers.
private bool isSameType(Type t1, Type t2)
{
    return t1.mutableOf().unSharedOf().equals(t2.mutableOf().unSharedOf());
}

/**
 * Determine whether an enum is combined with a different enum or with its base type.
 *
 * Both types need to provide the operator. All other types can decide whether they support enums.
 */
private bool isEnumMismatch(Type t1, Type t2)
{
    const isEnum1 = t1.isTypeEnum() !is null;
    const isEnum2 = t2.isTypeEnum() !is null;
    if ((!isEnum1 && !isEnum2) || isSameType(t1, t2) || !findOperator(t1, Operator.binary)
        || !findOperator(t2, Operator.binary))
        return false;
    return (isEnum1 && isEnum2) || isSameType(t1.toBasetype(), t2.toBasetype());
}

/**
 * Lower `!a` to `a.opHardwareUnary!"!"()`.
 *
 * Returns:
 * The analyzed result, or null if the operand does not provide the operator.
 */
Expression lowerNot(NotExp exp, Scope* sc)
{
    if (!findOperator(exp.e1, Operator.unary))
        return null;
    return callOperator(exp.loc, exp.e1, Operator.unary, toArguments(exp.loc, "!"), null, sc);
}

/**
 * Lower `condition ? a : b` to `daiku.core.hooks.select(condition, a, b)`.
 *
 * Both operands are always evaluated. This is only possible in `@logic` functions, as the
 * condition is evaluated during elaboration in all other functions.
 *
 * Params:
 *     exp = the expression
 *     condition = the condition, after semantic analysis
 *     sc = the current scope
 *
 * Returns:
 * The analyzed result, or null if the condition is not a hardware value.
 */
Expression lowerConditional(CondExp exp, Expression condition, Scope* sc)
{
    if (condition.isTypeExp() || !isHardware(condition.type, sc))
        return null;
    if (!checkCondition(exp.loc, "?:", condition, sc))
        return ErrorExp.get();
    auto e1 = resolveProperties(sc, exp.e1.expressionSemantic(sc));
    auto e2 = resolveProperties(sc, exp.e2.expressionSemantic(sc));
    if (auto type = expectedType(exp))
    {
        e1 = convertConstant(e1, type, sc);
        e2 = convertConstant(e2, type, sc);
    }
    convertOperands(EXP.question, e1, e2, sc);
    if (e1.isErrorExp() || e2.isErrorExp())
        return ErrorExp.get();
    return analyzeCall(callHook(exp.loc, "select", condition, e1, e2), sc);
}

/**
 * Verify that a hardware value can be used as a condition.
 *
 * Params:
 *     loc = location of the statement or the expression
 *     name = keyword or operator which uses the condition
 *     condition = the condition, which is a hardware value
 *     sc = the current scope
 *
 * Returns:
 * False if an error was reported.
 */
bool checkCondition(Loc loc, const(char)* name, Expression condition, Scope* sc)
{
    if (!isLogic(sc))
        error(loc, "`%s` can only depend on the hardware value `%s` in a `@logic` function", name,
            condition.toChars());
    else if (!isTruthValue(condition.type))
        error(loc, "the condition of `%s` has to be a `Bool`, but `%s` is a `%s`", name,
            condition.toChars(), condition.type.toChars());
    else
        return true;
    return false;
}

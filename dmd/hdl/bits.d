/**
 * Lowering of indices, slices and shifts, whose operands determine the type of the result.
 *
 * The operands are therefore evaluated at compile time and are passed as template arguments.
 */

module dmd.hdl.bits;

import dmd.arraytypes;
import dmd.astenums;
import dmd.declaration;
import dmd.dinterpret;
import dmd.dscope;
import dmd.dsymbol;
import dmd.dsymbolsem;
import dmd.errors;
import dmd.expression;
import dmd.expressionsem;
import dmd.globals;
import dmd.hdl.library;
import dmd.hdrgen : EXPtoString;
import dmd.id;
import dmd.init;
import dmd.location;
import dmd.mtype;
import dmd.optimize;
import dmd.typesem;

/**
 * Lower an index or a slice.
 *
 * `a[1]` becomes `a.opHardwareIndex!1()` and `a[1 .. 4]` becomes `a.opHardwareSlice!(1, 4)()`.
 *
 * Params:
 *     exp = the expression. Only `exp.e1` has been analyzed.
 *     sc = the current scope
 *
 * Returns:
 * The analyzed result, or null if `exp.e1` is not a hardware value.
 */
Expression lowerIndex(ArrayExp exp, Scope* sc)
{
    auto sd = findOperator(exp.e1, Operator.index);
    if (!sd)
        return null;
    if (exp.arguments.length != 1)
    {
        error(exp.loc, "`%s` needs one index or one slice", exp.toChars());
        return ErrorExp.get();
    }

    // Declare `$` in a new scope.
    auto length = new DotIdExp(exp.loc, new TypeExp(exp.loc, sd.type),
        toIdentifier(Operator.dollar));
    auto dollar = new VarDeclaration(exp.loc, Type.tsize_t, Id.dollar,
        new ExpInitializer(exp.loc, length));
    dollar.storage_class |= STC.manifest | STC.temp;
    auto symbols = new ScopeDsymbol();
    symbols.parent = sc.scopesym;
    symbols.symtab = new DsymbolTable();
    symbols.symtab.insert(dollar);
    auto inner = sc.push(symbols);
    dollar.dsymbolSemantic(inner);
    scope (exit)
        inner.pop();

    auto tiargs = new Objects();
    auto argument = (*exp.arguments)[0];
    auto interval = argument.isIntervalExp();
    foreach (each; interval ? [interval.lwr, interval.upr] : [argument])
    {
        auto constant = toConstant(each, interval ? "the bounds of a slice" : "an index", inner);
        if (!constant)
            return ErrorExp.get();
        tiargs.push(constant);
    }
    return callOperator(exp.loc, exp.e1, interval ? Operator.slice : Operator.index, tiargs, null,
        sc);
}

/**
 * Report an error for assignments to an index or a slice, which would only modify a copy.
 *
 * Returns:
 * The error, or null if `exp.e1` is not a hardware value.
 */
Expression checkIndexAssign(ArrayExp exp)
{
    if (!findOperator(exp.e1, Operator.index))
        return null;
    error(exp.loc, "single bits of `%s` can not be assigned", exp.e1.toChars());
    return ErrorExp.get();
}

/**
 * Lower a shift by a constant number of bits.
 *
 * `a << 2` becomes `a.opHardwareShift!("<<", 2)()`.
 *
 * Params:
 *     exp = the expression. Both operands have been analyzed.
 *     sc = the current scope
 *
 * Returns:
 * The analyzed result, or null if the left operand is not a hardware value.
 */
Expression lowerShift(BinExp exp, Scope* sc)
{
    if (!findOperator(exp.e1, Operator.shift))
        return null;
    auto count = toConstant(exp.e2, "the right operand of a shift", sc);
    if (!count)
        return ErrorExp.get();
    auto tiargs = toArguments(exp.loc, EXPtoString(exp.op));
    tiargs.push(count);
    return callOperator(exp.loc, exp.e1, Operator.shift, tiargs, null, sc);
}

/**
 * Evaluate an integer at compile time.
 *
 * Params:
 *     e = the expression
 *     description = describes the expression in the error message
 *     sc = the current scope
 *
 * Returns:
 * The value, or null if an error was reported.
 */
private Expression toConstant(Expression e, string description, Scope* sc)
{
    e = resolveProperties(sc, e.expressionSemantic(sc));
    if (e.isErrorExp())
        return null;
    auto value = e.optimize(WANTvalue);
    if (!value.isIntegerExp() && value.type.isIntegral())
    {
        const errors = global.startGagging();
        value = value.ctfeInterpret();
        global.endGagging(errors);
    }
    auto result = value.isIntegerExp();
    if (!result)
    {
        error(e.loc, "%.*s must be known at compile time, but `%s` is not",
            cast(int) description.length, description.ptr, e.toChars());
        return null;
    }
    if (!result.type.isUnsigned() && cast(long) result.toInteger() < 0)
    {
        error(e.loc, "%.*s can not be negative, but `%s` is `%lld`",
            cast(int) description.length, description.ptr, e.toChars(),
            cast(long) result.toInteger());
        return null;
    }
    return new IntegerExp(e.loc, result.toInteger(), Type.tuns32);
}

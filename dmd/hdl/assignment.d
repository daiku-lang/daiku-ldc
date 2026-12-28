/**
 * Lowering of assignments and declarations of hardware values.
 *
 * D assigns structs and static arrays by copying their contents, and does not call the assignment
 * operators of the elements in all cases. Hardware values need this call, as an assignment to a
 * register or a port is a part of the circuit.
 */

module dmd.hdl.assignment;

import dmd.astenums;
import dmd.declaration;
import dmd.dcast;
import dmd.dscope;
import dmd.dsymbolsem;
import dmd.errors;
import dmd.expression;
import dmd.expressionsem;
import dmd.func;
import dmd.hdl.library;
import dmd.id;
import dmd.location;
import dmd.mtype;
import dmd.opover : search_function;
import dmd.statement;
import dmd.tokens;
import dmd.typesem;

/**
 * Lower an assignment for which D does not call an assignment operator.
 *
 * `a = b` becomes `daiku.core.hooks.assign(a, b)`. Structs and static arrays are only lowered in
 * `@logic` functions. Enums are lowered in all functions.
 *
 * Params:
 *     exp = the assignment. Both operands have been analyzed.
 *     sc = the current scope
 *
 * Returns:
 * The analyzed result, or null if the assignment does not have to be modified.
 */
Expression lowerAssign(AssignExp exp, Scope* sc)
{
    if (exp.op != EXP.assign || exp.e1.isSliceExp())
        return null;
    auto type = exp.e1.type;
    auto base = type.toBasetype();
    if (!type.isTypeEnum())
    {
        if (!base.isTypeStruct() && !base.isTypeSArray())
            return null;
        if (auto ts = base.isTypeStruct())
        {
            // The assignment operator of a type is not replaced.
            auto operator = search_function(ts.sym, Id.opAssign);
            auto fd = operator ? operator.isFuncDeclaration() : null;
            if (operator && !(fd && fd.isGenerated))
                return null;
        }
        if (!isLogic(sc))
            return null;
    }

    if (!containsHardware(type, sc))
        return null;
    auto source = exp.e2;
    if (source.implicitConvTo(type))
        source = source.implicitCastTo(sc, type);
    return analyzeCall(callHook(exp.loc, "assign", exp.e1, source), sc);
}

/**
 * Lower `a = void`, which means that the value of `a` does not matter.
 *
 * The statement becomes `daiku.core.hooks.assignUndefined(a)`.
 *
 * Returns:
 * The analyzed result, or null if `exp` is a different assignment.
 */
Expression lowerVoidAssign(AssignExp exp, Scope* sc)
{
    // The parser only creates this expression for `= void`.
    auto te = exp.e2.isTypeExp();
    if (!te || te.type.ty != Tvoid || exp.op != EXP.assign)
        return null;
    auto sink = exp.e1.expressionSemantic(sc);
    if (sink.isErrorExp())
        return sink;
    if (!containsHardware(sink.type, sc))
    {
        error(exp.loc, "`= void` can only be assigned to a hardware value, not to `%s` of type"
            ~ " `%s`", sink.toChars(), sink.type.toChars());
        return ErrorExp.get();
    }
    return analyzeCall(callHook(exp.loc, "assignUndefined", sink), sc);
}

/**
 * Create a statement which passes the name of a local variable to the library.
 *
 * The statement is `daiku.core.hooks.setName(variable, "variable")`.
 *
 * Params:
 *     s = the statement which declares the variable
 *     sc = the current scope
 *
 * Returns:
 * The statement, or null if `s` does not declare a hardware value.
 */
Statement nameVariable(Statement s, Scope* sc)
{
    auto es = s.isExpStatement();
    auto de = es && es.exp ? es.exp.isDeclarationExp() : null;
    auto vd = de ? de.declaration.isVarDeclaration() : null;
    if (!vd || !vd.type || vd.isDataseg()
        || vd.storage_class & (STC.manifest | STC.ref_ | STC.temp) || !vd.type.isMutable())
        return null;
    const name = vd.ident.toString();
    if ((name.length >= 2 && name[0 .. 2] == "__") || !isLogic(sc))
        return null;
    if (!containsHardware(vd.type, sc))
        return null;
    auto call = callHook(vd.loc, "setName", new VarExp(vd.loc, vd),
        new StringExp(vd.loc, name));
    return new ExpStatement(vd.loc, call);
}

/**
 * Mark a variable as `scope` if it is initialized with a function literal in a `@logic` function.
 *
 * Such a function is only used while the circuit is built, so it does not need a closure. A closure
 * could not contain hardware values, as they have a destructor.
 */
void markLocalFunction(VarDeclaration vd, Scope* sc)
{
    auto ei = vd._init ? vd._init.isExpInitializer() : null;
    if (ei && ei.exp.isFuncExp() && isLogic(sc))
        vd.storage_class |= STC.scope_;
}

/**
 * Lowering of `return` statements which depend on hardware values.
 *
 * All values are collected in a variable, together with the condition of the `return` statement.
 * The function returns once at the end:
 * ---
 * if (a)                    auto returns = createReturnList!T();
 *     return x;             ifElse(a, { returns.addReturn(x); });
 * return y;                 return returns.finish(y);
 * ---
 */

module dmd.hdl.returns;

import dmd.arraytypes;
import dmd.astenums;
import dmd.blockexit;
import dmd.declaration;
import dmd.dcast;
import dmd.dscope;
import dmd.dsymbolsem;
import dmd.errors;
import dmd.expression;
import dmd.expressionsem;
import dmd.func;
import dmd.hdl.constants;
import dmd.hdl.control;
import dmd.hdl.library;
import dmd.identifier;
import dmd.init;
import dmd.location;
import dmd.mtype;
import dmd.statement;
import dmd.statementsem;
import dmd.typesem;

/// The values which are returned by a function.
private struct Returns
{
    VarDeclaration variable;

    // Declares the variable. It has to be inserted at the start of the function.
    Statement declaration;
}

// Only contains functions with at least one `return` which depends on a hardware value.
private __gshared Returns[void*] functions;

// Statements which have already been lowered.
private __gshared bool[void*] finished;

/**
 * Lower a `return` statement.
 *
 * Params:
 *     rs = the statement. It has not been analyzed.
 *     sc = the current scope
 *
 * Returns:
 * The analyzed result, or null if the statement does not have to be replaced. The returned
 * expression may be modified in this case.
 */
Statement lowerReturn(ReturnStatement rs, Scope* sc)
{
    if (!sc.func || cast(void*) rs in finished)
        return null;
    auto fd = functionOfBranch(sc.func);
    auto known = cast(void*) fd in functions;
    const isBranch = isInBranch(sc);
    if (!isBranch && !known)
        return null;
    if (sc.fes)
        return isBranch ? checkJump(rs.loc, "return", sc) : null;

    auto tf = fd.type.isTypeFunction();
    if (tf.isRef)
    {
        error(rs.loc, "a function can not return by reference if `return` depends on a hardware"
            ~ " value");
        return new ErrorStatement();
    }
    if (rs.exp)
    {
        if (tf.next)
            rs.exp = inferType(rs.exp, tf.next);
        rs.exp = resolveProperties(sc, rs.exp.expressionSemantic(sc));
        if (tf.next)
            rs.exp = convertConstant(rs.exp, tf.next, sc);
        if (rs.exp.isErrorExp())
            return new ErrorStatement();
    }
    auto type = rs.exp ? rs.exp.type : Type.tvoid;
    if (!tf.next)
        tf.next = type.mutableOf();
    else if (rs.exp && tf.next.ty != Tvoid)
    {
        rs.exp = rs.exp.implicitCastTo(sc, tf.next);
        if (rs.exp.isErrorExp())
            return new ErrorStatement();
    }
    if ((tf.next.ty == Tvoid) != (type.ty == Tvoid))
    {
        error(rs.loc, "`return` needs a value of type `%s`, not `%s`", tf.next.toChars(),
            type.toChars());
        return new ErrorStatement();
    }

    if (!known)
    {
        functions[cast(void*) fd] = declareReturns(rs.loc, fd, sc);
        known = cast(void*) fd in functions;
    }
    auto variable = new VarExp(rs.loc, known.variable);
    if (!isBranch)
    {
        // The other values take precedence over the last one.
        finished[cast(void*) rs] = true;
        auto call = rs.exp ? callMember(rs.loc, variable, "finish", rs.exp)
            : callMember(rs.loc, variable, "finish");
        rs.exp = analyzeCall(call, sc);
        return null;
    }
    auto call = rs.exp ? callMember(rs.loc, variable, "addReturn", rs.exp)
        : callMember(rs.loc, variable, "addReturn");
    return new ExpStatement(rs.loc, call).statementSemantic(sc);
}

/**
 * Complete a function after its body has been analyzed.
 *
 * Params:
 *     fd = the function
 *     sc = scope of the function body
 */
void finishFunction(FuncDeclaration fd, Scope* sc)
{
    auto known = cast(void*) fd in functions;
    if (!known || !fd.fbody || fd.fbody.isErrorStatement())
        return;
    auto statements = new Statements();
    statements.push(known.declaration);
    statements.push(fd.fbody);
    // Whether all cases are covered depends on the hardware conditions, so this is verified by the
    // library.
    if (blockExit(fd.fbody, fd, null) & BE.fallthru)
    {
        auto rs = new ReturnStatement(fd.endloc,
            callMember(fd.endloc, new VarExp(fd.endloc, known.variable), "finish"));
        finished[cast(void*) rs] = true;
        statements.push(rs.statementSemantic(sc));
    }
    fd.fbody = new CompoundStatement(fd.fbody.loc, statements);
}

/// Declare the variable for the values which are returned by a function.
private Returns declareReturns(Loc loc, FuncDeclaration fd, Scope* sc)
{
    // The outermost scope of the function
    auto outer = sc;
    for (auto each = sc; each; each = each.enclosing)
    {
        if (each.func is fd)
            outer = each;
    }

    auto tiargs = new Objects();
    tiargs.push(fd.type.isTypeFunction().next);
    auto value = analyzeCall(callHook(loc, "createReturnList", tiargs), sc);
    auto variable = new VarDeclaration(loc, null, Identifier.generateId("__returns"),
        new ExpInitializer(loc, value));
    variable.storage_class |= STC.temp;
    auto inner = outer.push();
    auto declaration = new ExpStatement(loc, new DeclarationExp(loc, variable))
        .statementSemantic(inner);
    inner.pop();
    return Returns(variable, declaration);
}

/**
 * Lowering of statements which depend on hardware values.
 *
 * All branches of a statement are executed when the circuit is built. The branches are therefore
 * converted to delegates, which are passed to a function of the library.
 */

module dmd.hdl.control;

import dmd.astenums;
import dmd.dscope;
import dmd.dsymbolsem;
import dmd.errors;
import dmd.expression;
import dmd.expressionsem;
import dmd.func;
import dmd.hdl.library;
import dmd.hdl.operators : checkCondition;
import dmd.location;
import dmd.mtype;
import dmd.statement;
import dmd.statementsem;
import dmd.tokens;
import dmd.typesem;

/**
 * Lower an `if` statement.
 *
 * `if (c) A else B` becomes `daiku.core.hooks.ifElse(c, { A }, { B })`.
 *
 * Params:
 *     ifs = the statement. The condition has been analyzed, but not the branches.
 *     sc = the current scope
 *
 * Returns:
 * The analyzed result, or null if the condition is not a hardware value.
 */
Statement lowerIf(IfStatement ifs, Scope* sc)
{
    if (ifs.condition.isTypeExp() || !isHardware(ifs.condition.type, sc))
        return null;
    if (!checkCondition(ifs.loc, "if", ifs.condition, sc))
        return new ErrorStatement();
    if (ifs.param)
    {
        error(ifs.loc, "a variable can not be declared in the condition of a hardware `if`");
        return new ErrorStatement();
    }

    auto arguments = [ifs.condition, toBranch(ifs.loc, ifs.endloc, ifs.ifbody)];
    if (ifs.elsebody)
        arguments ~= toBranch(ifs.loc, ifs.endloc, ifs.elsebody);
    return new ExpStatement(ifs.loc, callHook(ifs.loc, "ifElse", arguments)).statementSemantic(sc);
}

/**
 * Convert a statement to a delegate without parameters.
 *
 * Params:
 *     loc = start of the `if` statement
 *     endloc = end of the `if` statement
 *     body_ = the statement
 */
private Expression toBranch(Loc loc, Loc endloc, Statement body_)
{
    auto type = new TypeFunction(ParameterList(), Type.tvoid, LINK.d);
    auto literal = new FuncLiteralDeclaration(loc, endloc, type, TOK.delegate_, null);
    literal.fbody = body_ ? new CompoundStatement(loc, body_) : new CompoundStatement(loc);
    branches[cast(void*) literal] = true;
    return new FuncExp(loc, literal);
}

// The delegates which were created from branches.
private __gshared bool[void*] branches;

/// Returns: Whether the code in a scope is directly in the branch of a hardware `if`.
bool isInBranch(Scope* sc)
{
    return sc.func && isBranch(sc.func);
}

/// Returns: Whether a function was created from the branch of a hardware `if`.
bool isBranch(FuncDeclaration fd)
{
    return (cast(void*) fd in branches) !is null;
}

/// Returns: The function which contains a branch, or the function itself if it is not a branch.
FuncDeclaration functionOfBranch(FuncDeclaration fd)
{
    while (cast(void*) fd in branches)
        fd = fd.toParent2().isFuncDeclaration();
    return fd;
}

/**
 * Report an error if a statement leaves the branch of a hardware `if`.
 *
 * Params:
 *     loc = location of the statement
 *     name = keyword of the statement
 *     sc = the current scope
 *
 * Returns:
 * An error, or null if the statement is valid.
 */
Statement checkJump(Loc loc, const(char)* name, Scope* sc)
{
    if (!isInBranch(sc))
        return null;
    error(loc, "`%s` can not depend on a hardware value", name);
    return new ErrorStatement();
}

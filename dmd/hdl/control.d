/**
 * Lowering of statements which depend on hardware values.
 *
 * All branches of a statement are executed when the circuit is built. The branches are therefore
 * converted to delegates, which are passed to a function of the library.
 */

module dmd.hdl.control;

import dmd.arraytypes;
import dmd.astenums;
import dmd.denum;
import dmd.declaration;
import dmd.dinterpret;
import dmd.dscope;
import dmd.dsymbolsem;
import dmd.errors;
import dmd.expression;
import dmd.expressionsem;
import dmd.func;
import dmd.hdl.constants : convertConstant;
import dmd.hdl.library;
import dmd.hdl.operators : checkCondition, hasBinaryOperator;
import dmd.identifier;
import dmd.init;
import dmd.location;
import dmd.mtype;
import dmd.optimize;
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

/// One or more cases of a `switch` which execute the same statements.
private struct CaseGroup
{
    Loc loc;

    // Empty for `default`.
    Expression[] labels;
    Statement[] statements;
}

/**
 * Lower a `switch` statement.
 *
 * The statement becomes a chain of `if` statements, so the first matching case is used. The last
 * case does not have a condition. This is `default`, or the last case of a `final switch` which
 * covers all values.
 *
 * Params:
 *     ss = the statement. The condition has been analyzed, but not the body.
 *     sc = the current scope
 *
 * Returns:
 * The analyzed result, or null if the condition is not a hardware value.
 */
Statement lowerSwitch(SwitchStatement ss, Scope* sc)
{
    if (!hasBinaryOperator(ss.condition))
        return null;
    if (!isLogic(sc))
    {
        error(ss.loc, "`switch` can only depend on the hardware value `%s` in a `@logic` function",
            ss.condition.toChars());
        return new ErrorStatement();
    }

    CaseGroup[] groups;
    if (!collectCases(ss._body, groups, sc) || !finishCases(ss, groups, sc))
        return new ErrorStatement();

    // The condition is only evaluated once.
    auto name = Identifier.generateId("__switch");
    auto value = new VarDeclaration(ss.loc, null, name, new ExpInitializer(ss.loc, ss.condition));
    value.storage_class |= STC.temp;

    Statement chain;
    foreach_reverse (group; groups)
    {
        auto statements = new Statements();
        statements.pushSlice(group.statements);
        auto body_ = new ScopeStatement(group.loc, new CompoundStatement(group.loc, statements),
            ss.endloc);
        if (group.labels.length == 0)
        {
            chain = body_;
            continue;
        }
        Expression condition;
        foreach (label; group.labels)
        {
            auto equal = new EqualExp(EXP.equal, label.loc, new IdentifierExp(label.loc, name),
                label);
            condition = condition
                ? new LogicalExp(label.loc, EXP.orOr, condition, equal) : equal;
        }
        chain = new IfStatement(group.loc, null, condition, body_, chain, ss.endloc);
    }
    auto result = new CompoundStatement(ss.loc, new ExpStatement(ss.loc, value), chain);
    return new ScopeStatement(ss.loc, result, ss.endloc).statementSemantic(sc);
}

/**
 * Divide the body of a `switch` statement into its cases.
 *
 * Returns:
 * False if an error was reported.
 */
private bool collectCases(Statement s, ref CaseGroup[] groups, Scope* sc)
{
    if (!s)
        return true;
    // Expands `static if` and `static foreach`.
    if (auto statements = s.flatten(sc))
    {
        foreach (each; *statements)
        {
            if (!collectCases(each, groups, sc))
                return false;
        }
        return true;
    }
    if (auto scoped = s.isScopeStatement())
        return collectCases(scoped.statement, groups, sc);
    if (auto range = s.isCaseRangeStatement())
    {
        error(range.loc, "a range of cases is not supported for hardware values");
        return false;
    }

    if (auto forwarding = s.isForwardingStatement())
        return collectForwarded(forwarding, groups, sc);

    auto label = s.isCaseStatement();
    auto otherwise = s.isDefaultStatement();
    if (!label && !otherwise)
    {
        // The parser ends a case after `break`, so everything else can not be reached.
        error(s.loc, "a statement in a `switch` must be part of a `case`");
        return false;
    }

    // Labels without statements belong to the next case.
    if (groups.length == 0 || groups[$ - 1].statements.length != 0)
        groups ~= CaseGroup(s.loc);
    if (otherwise)
    {
        if (groups[$ - 1].labels.length != 0)
        {
            error(s.loc, "`default` can not be combined with other cases");
            return false;
        }
        groups[$ - 1].statements = toStatements(otherwise.statement);
        return true;
    }
    groups[$ - 1].labels ~= label.exp;
    // `case a, b:` is a nested statement.
    if (label.statement && label.statement.isCaseStatement())
        return collectCases(label.statement, groups, sc);
    groups[$ - 1].statements = toStatements(label.statement);
    return true;
}

/**
 * Add the cases which were generated by one iteration of `static foreach`.
 *
 * The labels and the statements can use the loop variable, which is declared in a separate scope.
 */
private bool collectForwarded(ForwardingStatement s, ref CaseGroup[] groups, Scope* sc)
{
    auto inner = sc.push(s.sym);
    scope (exit)
        inner.pop();
    // Declares the loop variable.
    if (s.statement.isExpStatement())
        return !s.statement.statementSemantic(inner).isErrorStatement();

    CaseGroup[] added;
    if (!collectCases(s.statement, added, inner))
        return false;
    foreach (ref group; added)
    {
        foreach (ref label; group.labels)
            label = resolveProperties(inner, label.expressionSemantic(inner)).optimize(WANTvalue);
        // `break` at the end has to remain visible.
        foreach (ref statement; group.statements)
        {
            if (!statement.isBreakStatement())
                statement = new ForwardingStatement(statement.loc, s.sym, statement);
        }
    }
    if (groups.length != 0 && groups[$ - 1].statements.length == 0 && added.length != 0)
    {
        added[0].labels = groups[$ - 1].labels ~ added[0].labels;
        groups = groups[0 .. $ - 1];
    }
    groups ~= added;
    return true;
}

/// Returns: The statements in a scope or in a compound statement.
private Statement[] toStatements(Statement s)
{
    if (!s)
        return null;
    if (auto scoped = s.isScopeStatement())
        return toStatements(scoped.statement);
    if (auto compound = s.isCompoundStatement())
    {
        Statement[] result;
        foreach (each; *compound.statements)
        {
            if (each)
                result ~= each;
        }
        // There is no need for another scope if this is the only statement.
        return result.length == 1 && result[0].isScopeStatement()
            ? toStatements(result[0]) : result;
    }
    return [s];
}

/**
 * Remove `break` from the end of all cases and verify that all values are covered.
 *
 * Returns:
 * False if an error was reported.
 */
private bool finishCases(SwitchStatement ss, ref CaseGroup[] groups, Scope* sc)
{
    bool success = true;
    size_t defaults = groups.length;
    foreach (index, ref group; groups)
    {
        auto last = group.statements.length ? group.statements[$ - 1] : null;
        auto jump = last ? last.isBreakStatement() : null;
        if (jump && !jump.ident)
            group.statements = group.statements[0 .. $ - 1];
        else if (index + 1 < groups.length && !endsWithReturn(last))
        {
            error(group.loc, "a `case` which depends on a hardware value must end with `break`");
            success = false;
        }
        if (group.labels.length == 0)
        {
            if (defaults != groups.length)
            {
                error(group.loc, "`switch` already has a `default`");
                success = false;
            }
            defaults = index;
        }
    }
    const hasDefault = defaults != groups.length;
    if (ss.isFinal)
        success = checkFinal(ss, groups, hasDefault, sc) && success;
    else if (!hasDefault)
    {
        error(ss.loc, "`switch` needs a `default`, unless it is a `final switch`");
        return false;
    }
    if (hasDefault)
    {
        // All other cases take precedence over `default`.
        groups = groups[0 .. defaults] ~ groups[defaults + 1 .. $] ~ groups[defaults];
    }
    else if (success)
    {
        // All values are covered, so the last case does not need a condition.
        groups[$ - 1].labels = null;
    }
    return success;
}

/// Returns: Whether a statement always returns from the function.
private bool endsWithReturn(Statement s)
{
    if (!s)
        return false;
    if (s.isReturnStatement())
        return true;
    if (auto forwarding = s.isForwardingStatement())
        return endsWithReturn(forwarding.statement);
    if (auto ifs = s.isIfStatement())
        return ifs.elsebody && endsWithReturn(ifs.ifbody) && endsWithReturn(ifs.elsebody);
    if (s.isScopeStatement() || s.isCompoundStatement())
    {
        auto statements = toStatements(s);
        return statements.length != 0 && endsWithReturn(statements[$ - 1]);
    }
    return false;
}

/**
 * Verify that a `final switch` covers all values which the bits of the condition can represent.
 *
 * All members of an enum need their own case. All other values need a case or a `default`. This
 * ensures that the behavior of invalid values is always specified explicitly.
 *
 * Returns:
 * False if an error was reported.
 */
private bool checkFinal(SwitchStatement ss, CaseGroup[] groups, bool hasDefault, Scope* sc)
{
    auto type = ss.condition.type.mutableOf().unSharedOf();
    const width = widthOf(ss.condition, sc);
    if (width == 0)
    {
        error(ss.loc, "`final switch` is not supported for values of type `%s`", type.toChars());
        return false;
    }

    bool success = true;
    Expression[] values;
    foreach (ref group; groups)
    {
        foreach (label; group.labels)
        {
            auto value = resolveProperties(sc, label.syntaxCopy().expressionSemantic(sc));
            value = convertConstant(value, type, sc);
            if (value.isErrorExp())
                return false;
            if (!value.type.mutableOf().equals(type))
            {
                error(label.loc, "the type of `%s` is `%s`, but `final switch` needs a value of"
                    ~ " type `%s`", label.toChars(), value.type.toChars(), type.toChars());
                success = false;
                continue;
            }
            value = value.ctfeInterpret();
            if (value.isErrorExp())
                return false;
            if (contains(values, value))
            {
                error(label.loc, "`final switch` already has a case for `%s`", label.toChars());
                success = false;
            }
            else
                values ~= value;
        }
    }
    if (!success)
        return false;

    if (auto te = type.isTypeEnum())
    {
        foreach (s; *te.sym.members)
        {
            auto member = s.isEnumMember();
            if (member && !contains(values, member.value))
            {
                error(ss.loc, "`final switch` has no case for `%s`", member.toPrettyChars());
                success = false;
            }
        }
    }
    if (!success)
        return false;

    // There can not be enough cases if the number of values does not fit in an integer.
    const isComplete = width < 64 && values.length == 1UL << width;
    if (!isComplete && !hasDefault)
    {
        if (width < 64)
            error(ss.loc, "`final switch` only covers %llu of the %llu values of `%s`",
                cast(ulong) values.length, 1UL << width, type.toChars());
        else
            error(ss.loc, "`final switch` does not cover all values of `%s`", type.toChars());
        errorSupplemental(ss.loc, "add a `default` for all other values");
        return false;
    }
    if (isComplete && hasDefault)
    {
        error(ss.loc, "the `default` of this `final switch` can not be reached, as all values have"
            ~ " a case");
        return false;
    }
    return true;
}

private bool contains(Expression[] values, Expression value)
{
    foreach (each; values)
    {
        if (each.equals(value))
            return true;
    }
    return false;
}

/// Returns: The number of bits of a hardware value, or zero for all other values.
private ulong widthOf(Expression e, Scope* sc)
{
    auto type = e.type.toBasetype();
    auto name = Identifier.idPool("width");
    if (!isHardware(type, sc) || !type.isTypeStruct().sym.search(e.loc, name))
        return 0;
    auto width = new DotIdExp(e.loc, new TypeExp(e.loc, type), name);
    auto value = width.expressionSemantic(sc).ctfeInterpret().isIntegerExp();
    return value ? value.toInteger() : 0;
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

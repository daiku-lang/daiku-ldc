/**
 * Verifies that `@logic` functions only describe hardware.
 *
 * The rules guarantee that such a function always describes the same circuit. Everything which is
 * neither a hardware value nor a component has to be known at compile time. The functions are
 * checked after they have been lowered, so all statements which depend on hardware values have
 * already been replaced.
 */

module dmd.hdl.checker;

import dmd.aggregate;
import dmd.astenums;
import dmd.attribsem : foreachUda;
import dmd.dclass;
import dmd.declaration;
import dmd.dinterpret;
import dmd.dscope;
import dmd.dstruct;
import dmd.dsymbol;
import dmd.errors;
import dmd.expression;
import dmd.func;
import dmd.globals;
import dmd.hdl.control : isBranch;
import dmd.hdl.library;
import dmd.id;
import dmd.identifier;
import dmd.location;
import dmd.mtype;
import dmd.optimize;
import dmd.root.string : startsWith;
import dmd.statement;
import dmd.tokens;
import dmd.typesem;
import dmd.visitor;
import dmd.visitor.postorder;

/**
 * Check a function after semantic analysis. Functions without the attribute `@logic` are ignored.
 *
 * Params:
 *     fd = the function
 *     sc = scope of the function body
 */
void checkLogic(FuncDeclaration fd, Scope* sc)
{
    // Function literals are a part of the function which contains them.
    if (!fd.fbody || fd.fbody.isErrorStatement() || fd.isFuncLiteralDeclaration()
        || !isLogicFunction(fd, sc))
        return;

    foreach (parameter; fd.parameters ? (*fd.parameters)[] : null)
    {
        if (parameter.storage_class & (STC.ref_ | STC.out_ | STC.lazy_))
            error(parameter.loc, "parameter `%s` of a `@logic` function must be passed by value",
                parameter.toChars());
    }
    scope checker = new LogicChecker(sc);
    checker.checkStatement(fd.fbody);
}

/// Returns: Whether a type is derived from the class `Component` in `daiku.core.component`.
private bool isComponent(Type type)
{
    auto tc = type.toBasetype().isTypeClass();
    for (auto cd = tc ? tc.sym : null; cd; cd = cd.baseClass)
    {
        if (cd.ident == Identifier.idPool("Component") && isLibraryModule(cd.parent, "component"))
            return true;
    }
    return false;
}

/**
 * Returns: Whether a function was added to a component by the library, for example `connect`.
 *
 * These functions can assign ports which are passed by reference.
 */
private bool isLibraryMember(FuncDeclaration fd)
{
    // The function can also be a template in the mixin.
    for (auto s = fd.parent; s && !s.isAggregateDeclaration(); s = s.parent)
    {
        auto tm = s.isTemplateMixin();
        if (tm && tm.tempdecl && isLibraryModule(tm.tempdecl.parent, "hooks"))
            return true;
    }
    return false;
}

/// Returns: Whether an expression can be evaluated at compile time.
private bool isConstant(Expression e)
{
    auto value = e.optimize(WANTvalue);
    if (value.isIntegerExp() || value.isRealExp() || value.isStringExp() || value.isNullExp())
        return true;
    const errors = global.startGagging();
    value = e.ctfeInterpret();
    return !global.endGagging(errors) && !value.isErrorExp();
}

/// Returns: Whether an expression is a function which was declared in the same `@logic` function.
private bool isLocalFunction(Expression e)
{
    auto type = e.type.toBasetype();
    return type.isTypeDelegate() || type.isPtrToFunction() !is null;
}

/**
 * Find the argument which was written in a call.
 *
 * If an argument has a destructor and a later one can throw an exception, the front end evaluates
 * the arguments before the call. It replaces `argument` by a variable `__pfx` or `__pfy`. For an
 * argument which is passed by reference, it creates `auto __pfy = &argument` and passes `*__pfy`.
 *
 * Params:
 *     e = an argument of a call after semantic analysis
 *
 * Returns: The initial value of the variable, or `e` if the argument was not replaced.
 */
private Expression originalArgument(Expression e)
{
    auto pointer = e.isPtrExp();
    auto variable = (pointer ? pointer.e1 : e).isVarExp();
    auto vd = variable ? variable.var.isVarDeclaration() : null;
    if (!vd || !(vd.storage_class & STC.temp) || !vd.ident.toString().startsWith("__pf"))
        return e;
    auto initializer = vd._init ? vd._init.isExpInitializer() : null;
    if (!initializer)
        return e;
    auto value = initializer.exp;
    if (value.isConstructExp() || value.isBlitExp())
        value = (cast(AssignExp) cast(void*) value).e2;
    if (!pointer)
        return value;
    auto address = value.isAddrExp();
    return address ? address.e1 : e;
}

private extern (C++) final class LogicChecker : StoppableVisitor
{
    alias visit = typeof(super).visit;

private:
    Scope* sc;

    // Operands which are assigned, or are a part of another operand.
    bool[void*] ignored;

    // The number of branches of hardware `if` statements which enclose the current expression.
    size_t branchDepth;

public:
    extern (D) this(Scope* sc) scope
    {
        this.sc = sc;
    }

    extern (D) void checkStatement(Statement s)
    {
        if (!s)
            return;
        final switch (s.stmt)
        {
            case STMT.Exp, STMT.DtorExp:
                return check((cast(ExpStatement) cast(void*) s).exp);
            case STMT.Compound, STMT.CompoundDeclaration:
                foreach (each; *(cast(CompoundStatement) cast(void*) s).statements)
                    checkStatement(each);
                return;
            case STMT.UnrolledLoop:
                foreach (each; *s.isUnrolledLoopStatement().statements)
                    checkStatement(each);
                return;
            case STMT.Scope:
                return checkStatement(s.isScopeStatement().statement);
            case STMT.Forwarding:
                return checkStatement(s.isForwardingStatement().statement);
            case STMT.Debug:
                return checkStatement(s.isDebugStatement().statement);
            case STMT.Return:
                return check(s.isReturnStatement().exp);
            case STMT.With:
                auto with_ = s.isWithStatement();
                check(with_.exp);
                return checkStatement(with_._body);
            case STMT.If:
                auto ifs = s.isIfStatement();
                if (!isConstant(ifs.condition))
                    error(ifs.loc, "the condition `%s` is neither a hardware value nor known at"
                        ~ " compile time", ifs.condition.toChars());
                checkStatement(ifs.ifbody);
                return checkStatement(ifs.elsebody);
            // These statements are generated for variables with a destructor.
            case STMT.TryFinally:
                return checkStatement(s.isTryFinallyStatement()._body);
            case STMT.TryCatch:
                auto tryCatch = s.isTryCatchStatement();
                if (tryCatch.catches.length == 1 && (*tryCatch.catches)[0].internalCatch)
                    return checkStatement(tryCatch._body);
                return reject(s, "`try`");
            case STMT.Error, STMT.Peel, STMT.StaticAssert, STMT.Import, STMT.Mixin,
                STMT.StaticForeach, STMT.Conditional, STMT.ScopeGuard, STMT.Pragma:
                return;
            case STMT.Asm, STMT.CompoundAsm, STMT.InlineAsm, STMT.GccAsm:
                return reject(s, "`asm`");
            case STMT.While, STMT.Do, STMT.For, STMT.Foreach, STMT.ForeachRange:
                error(s.loc, "a loop in a `@logic` function must be a `static foreach`");
                return;
            case STMT.Switch, STMT.Case, STMT.CaseRange, STMT.Default, STMT.GotoDefault,
                STMT.GotoCase, STMT.SwitchError:
                return reject(s, "`switch` on an ordinary value");
            case STMT.Throw:
                return reject(s, "`throw`");
            case STMT.Goto, STMT.Label, STMT.Break, STMT.Continue:
                return reject(s, "a jump");
            case STMT.Synchronized:
                return reject(s, "`synchronized`");
        }
    }

    private extern (D) void reject(Statement s, string description)
    {
        error(s.loc, "%.*s is not possible in a `@logic` function",
            cast(int) description.length, description.ptr);
    }

    /// Check an expression and all of its operands.
    private extern (D) void check(Expression e)
    {
        if (!e)
            return;
        scope finder = new OperandFinder();
        finder.ignored = &ignored;
        walkPostorder(e, finder);
        walkPostorder(e, this);
    }

    override void visit(Expression e)
    {
    }

    override void visit(DeclarationExp e)
    {
        auto vd = e.declaration.isVarDeclaration();
        if (!vd)
            return;
        auto ei = vd._init ? vd._init.isExpInitializer() : null;
        auto value = ei ? ei.exp : null;
        if (value && (value.isConstructExp() || value.isBlitExp()))
            value = (cast(AssignExp) cast(void*) value).e2;
        if (vd.storage_class & STC.manifest)
            return;
        check(value);
        if (vd.storage_class & STC.temp || !vd.type || vd.type.ty == Terror)
            return;
        if (vd.isDataseg())
            error(vd.loc, "a `@logic` function can not contain the static variable `%s`",
                vd.toChars());
        else if (isBundle(vd.type))
            error(vd.loc, "`%s` has the type of a port. Such a type can only be used in `port`",
                vd.toChars());
        else if (vd.storage_class & STC.ref_)
            error(vd.loc, "variable `%s` of a `@logic` function can not be a reference",
                vd.toChars());
        else if (!containsHardware(vd.type, sc) && !isComponent(vd.type)
            && !(value && (isLocalFunction(value) || isConstant(value))))
            error(vd.loc, "the value of variable `%s` is neither a hardware value nor known at"
                ~ " compile time", vd.toChars());
    }

    override void visit(FuncExp e)
    {
        const isConditional = isBranch(e.fd);
        branchDepth += isConditional;
        checkStatement(e.fd.fbody);
        branchDepth -= isConditional;
    }

    override void visit(NewExp e)
    {
        if (!isComponent(e.type))
            error(e.loc, "a `@logic` function can only create components, not `%s`",
                e.newtype.toChars());
    }

    override void visit(CondExp e)
    {
        if (!isConstant(e.econd))
            error(e.loc, "the condition `%s` is neither a hardware value nor known at compile time",
                e.econd.toChars());
    }

    override void visit(AssignExp e)
    {
        checkAssign(e);
    }

    override void visit(BinAssignExp e)
    {
        checkAssign(e);
    }

    override void visit(PostExp e)
    {
        checkAssign(e);
    }

    private extern (D) void checkAssign(BinExp e)
    {
        auto variable = e.e1.isVarExp();
        if ((variable && variable.var.storage_class & STC.temp)
            || containsHardware(e.e1.type, sc))
            return;
        if (isComponent(e.e1.type))
        {
            // The library verifies that the child can be assigned.
            if (branchDepth != 0)
                error(e.loc, "the child `%s` can not depend on a hardware value", e.e1.toChars());
            return;
        }
        error(e.loc, "`%s` is not a hardware value, so it can not be modified in a `@logic`"
            ~ " function", e.e1.toChars());
    }

    override void visit(CallExp e)
    {
        auto fd = e.f;
        if (auto sink = assignedOperand(e))
            checkSink(sink);
        if (fd)
        {
            const name = fd.ident.toString();
            if ((name.length > 10 && name[0 .. 10] == "opHardware") || fd.isDtorDeclaration()
                || isInLibraryModule(fd, "hooks"))
                return;
        }
        // The compiler creates copies of hardware values.
        auto constructor = fd ? fd.isCtorDeclaration() : null;
        if ((constructor && constructor.isCpCtor && containsHardware(e.type, sc))
            || isConstant(e))
            return;

        const isLogicCall = fd && isLogicFunction(fd, sc);
        const name = fd ? fd.toChars() : e.e1.toChars();
        auto type = e.type.toBasetype();
        if (!isLogicCall && type.ty != Tvoid && type.ty != Tnoreturn && !containsHardware(type, sc)
            && !isComponent(type))
            error(e.loc, "`%s` returns a value of type `%s`. A `@logic` function can only use"
                ~ " hardware values, components and compile-time values", name, e.type.toChars());

        auto tf = fd ? fd.type.isTypeFunction() : null;
        foreach (index, passed; e.arguments ? (*e.arguments)[] : null)
        {
            if (!passed)
                continue;
            auto argument = originalArgument(passed);
            if (!containsHardware(argument.type, sc) && !isComponent(argument.type)
                && !isLocalFunction(argument) && !isConstant(argument))
            {
                error(argument.loc, "argument `%s` of `%s` is neither a hardware value nor a"
                    ~ " component, and is not known at compile time", argument.toChars(), name);
                continue;
            }
            auto parameter = tf && index < tf.parameterList.length
                ? tf.parameterList[index] : null;
            if (parameter && parameter.isReference() && !fd.isGenerated
                && !isLibraryMember(fd) && isPlace(argument))
                error(argument.loc, "`%s` can not be passed by reference to `%s`",
                    argument.toChars(), name);
        }
    }

    override void visit(DotVarExp e)
    {
        if (cast(void*) e in ignored || !e.var.isVarDeclaration() || !containsHardware(e.type, sc)
            || isBundle(e.type))
            return;
        bool isOwn;
        bool isRegister;
        if (findDriver(e, isOwn, isRegister) == Driver.component && !isRegister)
            error(e.loc, isOwn ? "output `%s` can not be read"
                : "`%s` is an input of a child, so it can not be read", e.toChars());
    }

    /// Returns: The operand which is modified by a lowered assignment, or null for other calls.
    private extern (D) Expression assignedOperand(CallExp e)
    {
        if (!e.f)
            return null;
        if (e.f.ident == Id.opAssign)
        {
            auto dve = e.e1.isDotVarExp();
            return dve ? dve.e1 : null;
        }
        const name = e.f.ident.toString();
        if ((name != "assign" && name != "assignUndefined") || !isInLibraryModule(e.f, "hooks"))
            return null;
        return (*e.arguments)[0];
    }

    /**
     * Report an error if a signal is assigned which is driven by somebody else.
     *
     * The library verifies the direction of bundles, as it connects each of their signals.
     */
    private extern (D) void checkSink(Expression sink)
    {
        auto signal = sink;
        while (auto ie = signal.isIndexExp())
            signal = ie.e1;
        auto dve = signal.isDotVarExp();
        if (!dve || isBundle(dve.type))
            return;
        bool isOwn;
        bool isRegister;
        if (findDriver(dve, isOwn, isRegister) == Driver.other)
            error(sink.loc, isOwn ? "input `%s` can not be assigned"
                : "`%s` is an output of a child, so it can not be assigned", sink.toChars());
    }

    /// Returns: Whether an expression is a port or a register.
    private extern (D) bool isPlace(Expression e)
    {
        while (true)
        {
            if (auto ie = e.isIndexExp())
                e = ie.e1;
            else if (auto dve = e.isDotVarExp())
            {
                if (isComponent(dve.e1.type))
                    return true;
                e = dve.e1;
            }
            else
                return false;
        }
    }

    /// Returns: Whether a type is a struct whose fields have a direction.
    private extern (D) bool isBundle(Type type)
    {
        auto ts = type.baseElemOf().toBasetype().isTypeStruct();
        if (!ts)
            return false;
        foreach (field; ts.sym.fields)
        {
            if (hasAttribute(field, "input") || hasAttribute(field, "output"))
                return true;
        }
        return false;
    }

    private enum Driver
    {
        // The signal is not a part of a port.
        unknown,
        // The current component
        component,
        // The parent, or a child
        other,
    }

    /**
     * Determine who has to drive a signal of a port.
     *
     * Params:
     *     e = a field of a port
     *     isOwn = set to true for ports of the current component, and to false for the ports of a
     *         child
     *     isRegister = set to true if the port is a register
     */
    private extern (D) Driver findDriver(DotVarExp e, out bool isOwn, out bool isRegister)
    {
        // The fields from the signal to the port
        VarDeclaration[] fields;
        Expression each = e;
        while (true)
        {
            if (auto ie = each.isIndexExp())
            {
                each = ie.e1;
                continue;
            }
            auto dve = each.isDotVarExp();
            auto vd = dve ? dve.var.isVarDeclaration() : null;
            if (!vd)
                return Driver.unknown;
            if (vd.ident == Identifier.idPool("port") && isComponent(dve.e1.type))
            {
                isOwn = dve.e1.isThisExp() !is null;
                break;
            }
            fields ~= vd;
            each = dve.e1;
        }
        if (fields.length == 0)
            return Driver.unknown;
        isRegister = hasRegister(fields[$ - 1]);

        bool isOutput = true;
        foreach (field; fields)
        {
            // An input reverses the directions of its fields.
            if (hasAttribute(field, "input"))
                isOutput = !isOutput;
        }
        return isOutput == isOwn ? Driver.component : Driver.other;
    }

    private extern (D) bool hasRegister(VarDeclaration vd)
    {
        bool found;
        foreachUda(vd, sc, (Expression uda) {
            Dsymbol s;
            if (auto te = uda.isTypeExp())
                s = te.type.toDsymbol(sc);
            else if (auto template_ = uda.isTemplateExp())
                s = template_.td;
            else if (auto scope_ = uda.isScopeExp())
                s = scope_.sds;
            found = s && s.ident == Identifier.idPool("reg") && isInLibraryModule(s, "attribute");
            return found ? 1 : 0;
        });
        return found;
    }

    private extern (D) bool hasAttribute(VarDeclaration vd, string name)
    {
        return hasLibraryAttribute(vd, name, sc);
    }
}

/// Finds the operands of an expression whose value is not read.
private extern (C++) final class OperandFinder : StoppableVisitor
{
    alias visit = typeof(super).visit;

public:
    bool[void*]* ignored;

    extern (D) this() scope
    {
    }

    override void visit(Expression e)
    {
    }

    override void visit(DotVarExp e)
    {
        // The signal which is read is the outermost field.
        ignore(e.e1);
        if (auto fd = e.var.isFuncDeclaration())
        {
            if (fd.ident != Id.opAssign)
                (*ignored).remove(cast(void*) skipIndex(e.e1));
        }
    }

    override void visit(CallExp e)
    {
        if (!e.f || !e.arguments
            || (!isLibraryMember(e.f) && !isInLibraryModule(e.f, "hooks")))
            return;
        auto tf = e.f.type.isTypeFunction();
        foreach (index, argument; *e.arguments)
        {
            if (argument && index < tf.parameterList.length
                && tf.parameterList[index].isReference())
                ignore(originalArgument(argument));
        }
    }

    private extern (D) Expression skipIndex(Expression e)
    {
        while (auto ie = e.isIndexExp())
            e = ie.e1;
        return e;
    }

    private extern (D) void ignore(Expression e)
    {
        (*ignored)[cast(void*) skipIndex(e)] = true;
    }
}

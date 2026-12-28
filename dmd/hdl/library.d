/**
 * Interface between the compiler and the library.
 *
 * The compiler only uses modules in the package `daiku.core`. They are loaded when they are needed,
 * so it does not matter what is imported by the user. There are two kinds of hooks:
 *
 * $(UL
 *     $(LI Operators are member functions of the operands, similar to `opBinary` in D. Their names
 *         are listed in `Operator`. All types can provide them.)
 *     $(LI Everything else is a function in the module `daiku.core.hooks`.)
 * )
 *
 * Attributes and types are compared to the symbols in the library, not to their names.
 */

module dmd.hdl.library;

import core.stdc.stdarg : va_list;

import dmd.arraytypes;
import dmd.astenums;
import dmd.attribsem : foreachUda;
import dmd.common.outbuffer;
import dmd.console : Color;
import dmd.dimport;
import dmd.dmodule;
import dmd.dscope;
import dmd.dstruct;
import dmd.dsymbol;
import dmd.dsymbolsem;
import dmd.errors;
import dmd.expression;
import dmd.expressionsem;
import dmd.func;
import dmd.globals;
import dmd.identifier;
import dmd.location;
import dmd.mtype;
import dmd.opover : search_function;
import dmd.rootobject;
import dmd.typesem;

/// Names of the members which are used for operators.
enum Operator : string
{
    /// `a.binary!"<"(b)`: comparisons, `&&` and `||`
    binary = "opHardwareBinary",
    /// `b.binaryRight!"<"(a)`: the same operators, if `a` does not support them
    binaryRight = "opHardwareBinaryRight",
    /// `a.unary!"!"()`: `!a`
    unary = "opHardwareUnary",
    /// `a.index!i()`: `a[i]`
    index = "opHardwareIndex",
    /// `a.slice!(low, high)()`: `a[low .. high]`
    slice = "opHardwareSlice",
    /// The value of `$` in an index or a slice. This is a constant, not a function.
    dollar = "opHardwareDollar",
    /// `a.shift!("<<", count)()`: `a << count` and `a >> count`
    shift = "opHardwareShift",
    /**
     * `T.constant(value)`: conversion of a constant. This function is static. Its parameter is
     * either a `long` or a `bool`, which determines the constants that are accepted.
     */
    constant = "opHardwareConstant",
    /**
     * `T.constantCheck(value)`: returns an error message if the constant can not be converted, and
     * null otherwise. This function is optional. It is static and evaluated at compile time.
     */
    constantCheck = "opHardwareConstantCheck",
}

/// Returns: The identifier of an operator. Identifiers are unique, so they can be compared.
Identifier toIdentifier(Operator operator)
{
    return Identifier.idPool(cast(string) operator);
}

/**
 * Search for an operator. The base type is used for enums.
 *
 * Returns:
 * The struct which provides the operator, or null.
 */
StructDeclaration findOperator(Type type, Operator operator)
{
    if (!type)
        return null;
    auto ts = type.toBasetype().isTypeStruct();
    return ts && search_function(ts.sym, toIdentifier(operator)) ? ts.sym : null;
}

/// ditto
StructDeclaration findOperator(Expression e, Operator operator)
{
    // Types are also expressions in the AST, for example in `is(T == U)`.
    return e.isTypeExp() ? null : findOperator(e.type, operator);
}

/// Create a list which contains a single template argument.
Objects* toArguments(Loc loc, string value)
{
    auto result = new Objects();
    result.push(new StringExp(loc, value));
    return result;
}

/**
 * Call an operator, for example `e.opHardwareBinary!"<"(arguments)`.
 *
 * Params:
 *     loc = location of the operation in the source code
 *     e = the operand which provides the operator
 *     operator = the operator
 *     tiargs = the template arguments
 *     arguments = the arguments. They have already been analyzed.
 *     sc = the current scope
 *
 * Returns:
 * The analyzed call.
 */
Expression callOperator(Loc loc, Expression e, Operator operator, Objects* tiargs,
    Expression[] arguments, Scope* sc)
{
    auto callee = new DotTemplateInstanceExp(loc, e, toIdentifier(operator), tiargs);
    return analyzeCall(createCall(loc, callee, arguments), sc);
}

/**
 * Create a call of a function in the module `daiku.core.hooks`.
 *
 * Params:
 *     loc = location of the operation in the source code
 *     name = name of the function
 *     tiargs = the template arguments. Null if there are none or if they are deduced.
 *     arguments = the arguments
 *
 * Returns:
 * The call, which has not been analyzed.
 */
CallExp callHook(Loc loc, string name, Objects* tiargs, Expression[] arguments...)
{
    auto m = loadLibraryModule(loc, "hooks");
    if (!m)
        fatal();
    auto scope_ = new ScopeExp(loc, m);
    auto id = Identifier.idPool(name);
    auto callee = tiargs ? new DotTemplateInstanceExp(loc, scope_, id, tiargs)
        : new DotIdExp(loc, scope_, id);
    return createCall(loc, callee, arguments);
}

/// ditto
CallExp callHook(Loc loc, string name, Expression[] arguments...)
{
    return callHook(loc, name, null, arguments);
}

/// Create a call of a member function.
CallExp callMember(Loc loc, Expression e, string name, Expression[] arguments...)
{
    return createCall(loc, new DotIdExp(loc, e, Identifier.idPool(name)), arguments);
}

private CallExp createCall(Loc loc, Expression callee, Expression[] arguments)
{
    auto expressions = new Expressions();
    expressions.pushSlice(arguments);
    return new CallExp(loc, callee, expressions);
}

/**
 * Analyze a call of a hook.
 *
 * If the hook reports an error, it is reported at the location of the call. Otherwise, the user
 * would see a location in the library. The arguments must have been analyzed already.
 */
Expression analyzeCall(CallExp call, Scope* sc)
{
    // The expression is modified by the analysis.
    auto callee = call.e1;
    const count = call.arguments.length;
    string message;
    auto result = reportAtLocation(call.loc, () => call.expressionSemantic(sc), message);
    if (!result.isErrorExp())
        return result;

    // D only reports the errors in a template instance once.
    const key = describeCall(callee, (*call.arguments)[0 .. count]);
    if (message !is null)
        knownErrors[key] = message;
    else
    {
        auto known = key in knownErrors;
        message = known ? *known : "the operation is not possible for these operands";
        error(call.loc, "%.*s", cast(int) message.length, message.ptr);
    }
    return result;
}

/// Create a text which is identical for all calls of the same function.
private string describeCall(Expression callee, Expression[] arguments)
{
    OutBuffer buffer;
    if (auto instance = callee.isDotTemplateInstanceExp())
        buffer.printf("%s.%s", instance.e1.type ? instance.e1.type.toChars() : "",
            instance.ti.toChars());
    else
        buffer.writestring(callee.toChars());
    foreach (argument; arguments)
        buffer.printf(", %s", argument.type ? argument.type.toChars() : argument.toChars());
    return buffer.extractSlice().idup;
}

// The errors which have been reported by `analyzeCall`.
private __gshared string[string] knownErrors;

/**
 * Run a part of the semantic analysis and report its first error at a different location.
 *
 * Params:
 *     loc = the location which is used for the error
 *     analyze = returns the analyzed expression
 *     message = set to the error. Null if there is no error, or if it has no message.
 *
 * Returns:
 * The result of `analyze`, or an error.
 */
private Expression reportAtLocation(Loc loc, scope Expression delegate() analyze,
    out string message)
{
    string first;
    bool isStaticAssert;
    auto previousHandler = diagnosticHandler;
    diagnosticHandler = (const ref SourceLoc location, Color color, const(char)* header,
        const(char)* format, va_list arguments, const(char)* prefix1, const(char)* prefix2) nothrow
    {
        import core.stdc.string : strcmp, strncmp;

        const isError = strcmp(header, "Error: ") == 0;
        // Supplemental messages belong to the previous error. Everything else is not modified.
        if (!isError && strcmp(header, "       ") != 0)
            return previousHandler ? previousHandler(location, color, header, format, arguments,
                prefix1, prefix2) : false;
        if (isError)
        {
            OutBuffer buffer;
            buffer.vprintf(format, arguments);
            const text = buffer.extractSlice().idup;
            if (first is null)
                first = removeAssertPrefix(text);
            isStaticAssert = isStaticAssert || strncmp(format, "static assert", 13) == 0;
        }
        return true;
    };
    // The compiler usually stops after a `static assert`.
    auto previousFatalHandler = fatalErrorHandler;
    fatalErrorHandler = ()
    {
        if (isStaticAssert)
            return true;
        // The error has not been printed yet.
        diagnosticHandler = previousHandler;
        fatalErrorHandler = previousFatalHandler;
        error(loc, "%.*s", cast(int) first.length, first.ptr);
        return previousFatalHandler && previousFatalHandler();
    };
    const errors = global.errors;
    auto result = analyze();
    diagnosticHandler = previousHandler;
    fatalErrorHandler = previousFatalHandler;
    if (global.errors == errors && !(result && result.isErrorExp()))
        return result;

    message = first;
    if (message !is null)
        error(loc, "%.*s", cast(int) message.length, message.ptr);
    return ErrorExp.get();
}

/// Remove `static assert:  "..."` from a message.
private string removeAssertPrefix(string message) nothrow
{
    enum prefix = `static assert:  "`;
    return message.length > prefix.length && message[0 .. prefix.length] == prefix
        ? message[prefix.length .. $ - 1] : message;
}

/**
 * Load a module of the package `daiku.core`.
 *
 * Returns:
 * The module, or null if an error was reported.
 */
Module loadLibraryModule(Loc loc, string name)
{
    if (auto known = name in libraryModules)
        return *known;
    auto packages = [Identifier.idPool("daiku"), Identifier.idPool("core")];
    auto statement = new Import(Loc.initial, packages, Identifier.idPool(name), null, true);
    // Only the error for a missing module is replaced.
    const errors = global.startGagging();
    statement.load(null);
    global.endGagging(errors);
    auto m = statement.mod;
    if (!m)
    {
        error(loc, "the module `daiku.core.%.*s` is required to describe hardware, "
            ~ "but was not found", cast(int) name.length, name.ptr);
        return null;
    }
    libraryModules[name] = m;
    m.importAll(null);
    m.dsymbolSemantic(null);
    return m;
}

private __gshared Module[string] libraryModules;

/// Returns: Whether a symbol is the module `daiku.core.name`.
bool isLibraryModule(Dsymbol s, string name)
{
    auto m = s ? s.isModule() : null;
    return m && m.ident == Identifier.idPool(name) && m.md && m.md.packages.length == 2
        && m.md.packages[0] == Identifier.idPool("daiku")
        && m.md.packages[1] == Identifier.idPool("core");
}

/// Returns: Whether a symbol is declared in the module `daiku.core.name`, at any level.
bool isInLibraryModule(Dsymbol s, string name)
{
    while (s && !s.isModule())
        s = s.parent;
    return isLibraryModule(s, name);
}

/// Returns: Whether a type is the struct `name` in the module `daiku.core.moduleName`.
bool isLibraryType(Type type, string moduleName, string name)
{
    auto ts = type ? type.isTypeStruct() : null;
    return ts && ts.sym.ident == Identifier.idPool(name)
        && isLibraryModule(ts.sym.parent, moduleName);
}

/// Returns: Whether a type is `Bool`, or an enum with this base type.
bool isTruthValue(Type type)
{
    return type && isLibraryType(type.toBasetype(), "types", "Bool");
}

/// Returns: Whether a declaration has an attribute of the module `daiku.core.attribute`.
bool hasLibraryAttribute(Dsymbol s, string name, Scope* sc)
{
    // Most declarations do not have any attributes.
    if (!s.userAttribDecl)
        return false;
    bool found;
    foreachUda(s, sc, (Expression uda) {
        found = isLibraryType(uda.type, "attribute", name);
        return found ? 1 : 0;
    });
    return found;
}

/**
 * Search for a hardware type in a type.
 *
 * Hardware types are structs with the attribute `@hardware`. The type itself, the fields of a
 * struct and the elements of static arrays are considered.
 *
 * Returns:
 * Whether there is a hardware type.
 */
bool containsHardware(Type type, Scope* sc)
{
    if (!type)
        return false;
    if (isHardware(type.baseElemOf(), sc))
        return true;
    auto ts = type.baseElemOf().toBasetype().isTypeStruct();
    if (!ts || !ts.sym.determineFields())
        return false;
    foreach (field; ts.sym.fields)
    {
        if (containsHardware(field.type, sc))
            return true;
    }
    return false;
}

/// Returns: Whether a type is a hardware type, or an enum whose base type is a hardware type.
bool isHardware(Type type, Scope* sc)
{
    auto ts = type ? type.toBasetype().isTypeStruct() : null;
    if (!ts)
        return false;
    if (auto known = cast(void*) ts.sym in hardwareTypes)
        return *known;
    const result = hasLibraryAttribute(ts.sym, "hardware", sc);
    hardwareTypes[cast(void*) ts.sym] = result;
    return result;
}

// The attributes of a declaration do not change. The declarations are never freed.
private __gshared bool[void*] hardwareTypes;
private __gshared bool[void*] logicFunctions;

/**
 * Find the function to which the code in a scope belongs.
 *
 * Function literals are a part of the function which contains them. This includes the branches of
 * lowered `if` statements.
 */
FuncDeclaration enclosingFunction(Scope* sc)
{
    auto fd = sc.func;
    while (fd && fd.isFuncLiteralDeclaration())
    {
        auto parent = fd.toParent2();
        auto outer = parent ? parent.isFuncDeclaration() : null;
        if (!outer)
            break;
        fd = outer;
    }
    return fd;
}

/// Returns: Whether the code in a scope belongs to a `@logic` function.
bool isLogic(Scope* sc)
{
    if (!sc)
        return false;
    auto fd = enclosingFunction(sc);
    return fd && isLogicFunction(fd, sc);
}

/// Returns: Whether a function has the attribute `@logic`.
bool isLogicFunction(FuncDeclaration fd, Scope* sc)
{
    if (!fd.userAttribDecl)
        return false;
    if (auto known = cast(void*) fd in logicFunctions)
        return *known;

    bool isHidden;
    foreachUda(fd, sc, (Expression uda) {
        // A package with this name hides the attribute, which would be ignored otherwise.
        auto se = uda.isScopeExp();
        if (!se || se.sds.ident != Identifier.idPool("logic"))
            return 0;
        error(fd.loc, "`@logic` refers to the %s `%s` instead of the attribute", se.sds.kind(),
            se.sds.toChars());
        isHidden = true;
        return 1;
    });
    const result = isHidden || hasLibraryAttribute(fd, "logic", sc);
    logicFunctions[cast(void*) fd] = result;
    return result;
}

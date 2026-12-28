/**
 * Declarations of ports.
 *
 * Structs with the attribute `@port` are completed before their members are analyzed. All members
 * need a direction, which is either `@input` or `@output`.
 *
 * The attributes are the structs in the module `daiku.core.attribute`. How they are imported does
 * not matter. Other attributes with the same names are not affected.
 */

module dmd.hdl.declarations;

import dmd.aggregate;
import dmd.aliasthis;
import dmd.arraytypes;
import dmd.astenums;
import dmd.attrib;
import dmd.dclass;
import dmd.declaration;
import dmd.dscope;
import dmd.dstruct;
import dmd.dsymbol;
import dmd.dsymbolsem;
import dmd.dtemplate : TemplateMixin;
import dmd.errors;
import dmd.expression;
import dmd.expressionsem;
import dmd.globals;
import dmd.hdl.library;
import dmd.identifier;
import dmd.location;
import dmd.mtype;

// Declarations which have already been completed. Their analysis can be repeated.
private __gshared bool[void*] completed;

/**
 * Report an error for a class with the attribute `@port`.
 *
 * Params:
 *     cd = the class
 *     sc = the scope which contains the class
 */
void completeClass(ClassDeclaration cd, Scope* sc)
{
    if (!cd.userAttribDecl || cast(void*) cd in completed)
        return;
    if (hasAttribute(cd, "port", sc))
        error(cd.loc, "`@port` can only be used for a struct, not for the %s `%s`", cd.kind(),
            cd.toChars());
}

/**
 * Complete a struct if it is a port.
 *
 * Has to be called before the members are analyzed.
 *
 * Params:
 *     sd = the struct
 *     sc = the scope which contains the struct
 */
void completeStruct(StructDeclaration sd, Scope* sc)
{
    if (!sd.userAttribDecl || cast(void*) sd in completed)
        return;
    if (hasAttribute(sd, "port", sc))
        completePort(sd, sc);
}

/// Report an error for a struct without a name if it is a port, but not in a component.
void checkAnonymous(AnonDeclaration ad, Scope* sc)
{
    if (sc.userAttribDecl && hasAttribute(sc.userAttribDecl, "port", sc))
        error(ad.loc, "`@port struct` needs a name, unless it is the port of a component");
}

private void completePort(StructDeclaration sd, Scope* sc)
{
    completed[cast(void*) sd] = true;
    sd.storage_class |= STC.static_;
    completePortMembers(sd.members, sc, false);
}

/**
 * Complete the members of a port.
 *
 * Params:
 *     members = the members
 *     sc = the scope which contains the component or the port
 *     hasDirection = true if an enclosing attribute specifies the direction
 */
private void completePortMembers(Dsymbols* members, Scope* sc, bool hasDirection)
{
    if (!members)
        return;
    foreach (ref member; *members)
    {
        if (!member)
            continue;
        if (auto vd = member.isVarDeclaration())
        {
            if (!hasDirection
                && !(vd.storage_class & (STC.manifest | STC.static_ | STC.gshared)))
            {
                error(vd.loc, "port `%s` needs a direction, either `@input` or `@output`",
                    vd.ident.toChars());
            }
        }
        else if (auto ad = member.isAttribDeclaration())
        {
            const isInput = resolveAttributes(ad, sc, "input");
            const isOutput = resolveAttributes(ad, sc, "output");
            eachBlock(ad, (block) =>
                completePortMembers(block, sc, hasDirection || isInput || isOutput));
        }
    }
}

/// Call a function for all lists of members in a declaration such as `static if`.
private void eachBlock(AttribDeclaration ad, scope void delegate(Dsymbols*) visit)
{
    // Structs and unions without a name have members of their own.
    if (ad.isAnonDeclaration())
        return;
    visit(ad.decl);
    if (ad.dsym == DSYM.conditionalDeclaration || ad.dsym == DSYM.staticIfDeclaration)
        visit((cast(ConditionalDeclaration) cast(void*) ad).elsedecl);
}

/// Returns: The type which is declared by a symbol, or null. The symbol can also be an alias.
private Type typeOf(Dsymbol s)
{
    return s ? s.toAlias().getType() : null;
}

/**
 * Determine whether a declaration has an attribute.
 *
 * Params:
 *     s = the declaration
 *     name = name of the struct in the module `daiku.core.attribute`
 *     sc = scope in which the attributes are resolved
 */
private bool hasAttribute(Dsymbol s, string name, Scope* sc)
{
    return hasAttribute(s.userAttribDecl, name, sc);
}

/// ditto
private bool hasAttribute(UserAttributeDeclaration uad, string name, Scope* sc)
{
    bool found;
    for (; uad && !found; uad = uad.userAttribDecl is uad ? null : uad.userAttribDecl)
    {
        eachAttribute(uad, (ref e) {
            found = found || resolve(e, name, sc);
        });
    }
    return found;
}

/**
 * Replace an attribute by the struct to which it refers, so that it can not refer to anything else
 * later.
 *
 * Returns:
 * Whether the declaration contains the attribute.
 */
private bool resolveAttributes(AttribDeclaration ad, Scope* sc, string name)
{
    if (ad.dsym != DSYM.userAttributeDeclaration)
        return false;
    bool found;
    eachAttribute(cast(UserAttributeDeclaration) cast(void*) ad, (ref e) {
        if (auto sd = resolve(e, name, sc))
        {
            e = new TypeExp(e.loc, sd.type);
            found = true;
        }
    });
    return found;
}

/// Call a function for all attributes of a single declaration.
private void eachAttribute(UserAttributeDeclaration uad,
    scope void delegate(ref Expression) visit)
{
    // Lists of attributes are nested if there is more than one.
    static void visitAll(Expressions* attributes, scope void delegate(ref Expression) visit)
    {
        if (!attributes)
            return;
        foreach (ref e; *attributes)
        {
            if (!e)
                continue;
            if (auto list = e.isTupleExp())
                visitAll(list.exps, visit);
            else
                visit(e);
        }
    }

    visitAll(uad.atts, visit);
}

/**
 * Determine whether an attribute refers to a struct in the module `daiku.core.attribute`.
 *
 * This is possible before the attributes are analyzed, which would be too early at this point.
 *
 * Returns:
 * The struct, or null if the attribute refers to something else.
 */
private StructDeclaration resolve(Expression e, string name, Scope* sc)
{
    Dsymbol scopesym;
    Type result;
    auto type = e.isTypeExp() ? e.isTypeExp().type : null;
    auto ti = type ? type.isTypeIdentifier() : null;
    if (type && type.isTypeStruct())
        result = type;
    else if (auto ie = e.isIdentifierExp())
        result = typeOf(sc.search(Loc.initial, ie.ident, scopesym, SearchOpt.ignoreErrors));
    else if (ti && ti.idents.length == 0)
        result = typeOf(sc.search(Loc.initial, ti.ident, scopesym, SearchOpt.ignoreErrors));
    else if (ti || e.isDotIdExp())
    {
        // A qualified name, such as `daiku.core.attribute.port`
        const errors = global.startGagging();
        auto te = e.syntaxCopy().expressionSemantic(sc).isTypeExp();
        global.endGagging(errors);
        result = te ? te.type : null;
    }
    return isLibraryType(result, "attribute", name) ? result.isTypeStruct().sym : null;
}

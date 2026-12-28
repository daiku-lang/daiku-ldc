/**
 * Enums which have a hardware type as their base type.
 *
 * The members can be specified as integers, which are converted to the base type. The next number
 * is used for members without a value, like for all other enums.
 */

module dmd.hdl.enums;

import dmd.astenums;
import dmd.denum;
import dmd.dscope;
import dmd.dsymbolsem;
import dmd.errors;
import dmd.expression;
import dmd.expressionsem;
import dmd.hdl.library;
import dmd.mtype;
import dmd.optimize;
import dmd.typesem;

// The values of all members which were specified as integers.
private __gshared ulong[void*] numbers;

/**
 * Determine the value of a member as an integer.
 *
 * This function has to be called before the member is analyzed. It does nothing if the base type is
 * not a hardware type.
 *
 * Params:
 *     em = the member. Its value is set if there is none.
 *     sc = scope of the enum
 *
 * Returns:
 * False if an error was reported.
 */
bool numberMember(EnumMember em, Scope* sc)
{
    if (!findOperator(em.ed.memtype, Operator.constant))
        return true;

    if (em.value)
    {
        em.value = resolveProperties(sc, em.value.expressionSemantic(sc));
        auto value = em.value.optimize(WANTvalue).isIntegerExp();
        if (value)
            numbers[cast(void*) em] = value.toInteger();
        return true;
    }

    EnumMember previous;
    foreach (s; *em.ed.members)
    {
        auto other = s.isEnumMember();
        if (other is em)
            break;
        if (other)
            previous = other;
    }
    ulong number = 0;
    if (previous)
    {
        previous.dsymbolSemantic(previous._scope);
        auto known = cast(void*) previous in numbers;
        if (!known)
        {
            error(em.loc, "`%s` needs a value, as the value of `%s` is not an integer",
                em.toChars(), previous.toChars());
            return false;
        }
        number = *known + 1;
    }
    numbers[cast(void*) em] = number;
    em.value = new IntegerExp(em.loc, number, Type.tint64);
    return true;
}

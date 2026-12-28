/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
EXTRA_SOURCES: ../compilable/imports/hardware.d ../compilable/imports/daiku/core/hooks.d ../compilable/imports/daiku/core/types.d
RUN_OUTPUT:
---
Success
---
*/
import core.stdc.stdio : printf;
import imports.hardware;

alias Small = Number!9;
alias Large = Number!99;

struct Pair
{
    Small a;
    Truth b;
}

enum limit = 7;

int twice(int value)
{
    return 2 * value;
}

Small argument(Small value)
{
    return value;
}

Pair both(Small a, Truth b)
{
    return Pair(a, b);
}

Small result(bool condition)
{
    if (condition)
        return 3;
    return limit;
}

// Other overloads take precedence.
string overloaded(int)
{
    return "int";
}

string overloaded(Small)
{
    return "Small";
}

string byKind(Small)
{
    return "Small";
}

string byKind(Truth)
{
    return "Truth";
}

// Template parameters are not deduced from the expected type.
string deduced(T)(T)
{
    return T.stringof;
}

// Ordinary types with a constructor are not affected.
struct Ordinary
{
    int value;

    this(int value)
    {
        this.value = value + 1;
    }
}

// The check is optional, and the conversion is not evaluated at compile time.
struct Unchecked
{
    long value;

    static Unchecked opHardwareConstant(long value)
    {
        assert(!__ctfe);
        return Unchecked(value);
    }
}

@logic Small conditional(Bool condition, Small value)
{
    Small a = condition ? 1 : 2;
    Small b = condition ? value : 4;
    return condition ? a + b : 0;
}

void main()
{
    assert(argument(5).value == 5);
    assert(argument(limit).value == 7);
    enum four = twice(2);
    assert(argument(four).value == 4);
    immutable six = 6;
    assert(argument(six).value == 6);
    assert(both(b: true, a: 1) == Pair(Small(1), Truth(true)));
    assert(result(true).value == 3 && result(false).value == 7);
    assert(overloaded(5) == "int" && overloaded(Small(5)) == "Small");
    assert(byKind(5) == "Small" && byKind(true) == "Truth");
    assert(deduced(5) == "int");

    Small a = 5;
    assert(a.value == 5);
    a = 6;
    assert(a.value == 6);
    Truth b = true;
    assert(b.value);
    b = false;
    assert(!b.value);
    Pair pair = Pair(2, true);
    assert(pair.a.value == 2);
    Small[2] array = [3, 4];
    assert(array[1].value == 4);

    assert((a + 1).value == 7);
    assert(a == 6 && 6 == a && !(a == 7));

    assert(conditional(Bool("true"), Small(8)).value == 9);
    assert(conditional(Bool("false"), Small(8)).value == 0);

    Unchecked unchecked = 1000;
    assert(unchecked.value == 1000);

    Ordinary ordinary = 5;
    assert(ordinary.value == 6);
    static assert(!__traits(compiles, { ordinary = 5; }));
    printf("Success\n");
}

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

struct Pair
{
    Value a;
    Value[2] b;
}

struct Custom
{
    Value a;

    void opAssign(Custom other)
    {
        note("custom");
    }
}

struct Ordinary
{
    int[2] a;
}

enum Kind : Value
{
    a = Value("A"),
    b = Value("B"),
}

__gshared Pair pair;
__gshared Value[2] array;
__gshared Value value;
__gshared Kind kind;
__gshared Custom custom;
__gshared Ordinary ordinary;

@logic void assignments()
{
    pair = Pair();
    array = [value, value];
    kind = Kind.b;
    value = Value("x");
    custom = Custom();
    pair.b = array;
}

@logic void voids()
{
    pair = void;
    pair.a = void;
    array[1] = void;
    kind = void;
}

@logic void names(Value parameter)
{
    Value first = parameter;
    auto second = first;
    Pair third;
    const fourth = first;
    enum fifth = Value("constant");
    immutable sixth = 6;
    {
        Value inner;
    }
}

void plain()
{
    // Only enums are lowered in other functions.
    pair = Pair();
    array = [value, value];
    kind = Kind.b;
    ordinary = Ordinary([1, 2]);
    Value local;
}

void main()
{
    assert(record({ assignments(); }) == "Pair=;Value[2]=;Kind=;Value=;custom;Value[2]=;");
    assert(value.text == "x");
    assert(record({ voids(); }) == "Pair=void;Value=void;Value=void;Kind=void;");
    assert(record({ names(value); }) == "Value first;Value second;Pair third;Value inner;");
    assert(record({ plain(); }) == "Kind=;");
    assert(ordinary.a[1] == 2);
    printf("Success\n");
}

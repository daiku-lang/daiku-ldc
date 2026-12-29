/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
EXTRA_SOURCES: ../compilable/imports/hardware.d ../compilable/imports/daiku/core/hooks.d ../compilable/imports/daiku/core/types.d ../compilable/imports/daiku/core/component.d
RUN_OUTPUT:
---
Success
---
*/
import core.stdc.stdio : printf;
import daiku.core.component;
import daiku.core.hooks : created, externalName, undefinedValue;
import imports.hardware;

alias attributes(alias symbol) = __traits(getAttributes, symbol);

/// Documentation
@port struct Stream(T)
{
    @output T data;
    @input Bool ready;

    @logic Bool both() => ready && data;
}

@component abstract class Base(uint count)
{
    @port struct
    {
        @input Value[count] a;
        @output Value b;
    }
}

@component class Derived : Base!2
{
    @logic void update()
    {
        port.b = port.a[1];
    }
}

@component extern(Verilog, "external") @(1) final class Complete(T, bool hasExtra = false)
    if (is(T == Value))
{
    @port struct
    {
        @input Value first, second;
        @output @reg Value third;
        @(1) @reg @output Value fourth = void;
        @(output, 2) Value fifth;
        static if (hasExtra)
            @input Value extra;
        else
        {
            @input
            {
                Value otherwise;
                Value another;
            }
        }
        enum constant = 3;
        // These names do not hide the attributes.
        @input Stream!T input;
        @output Stream!T output;
    }

    @reg Value a = void;
    @reg
    {
        Value b;
        Value c = void;
    }
    Derived child;

    @logic void update()
    {
        child.a[0] = port.first;
    }
}

extern(Verilog) @component class Named
{
}

static assert(is(Stream!Value == struct));
static assert(is(attributes!(Stream!(Value).data)[0] == output));
static assert(is(attributes!(Stream!(Value).ready)[0] == input));

static assert(is(Base!2 : Component) && is(Derived : Base!2));
static assert(is(typeof(Derived.port) == Base!(2).Port));

alias C = Complete!Value;
static assert(is(C : Component) && is(typeof(C.port) == C.Port));
static assert(is(attributes!(C.Port.first)[0] == input));
static assert(is(attributes!(C.Port.second)[0] == input));
static assert(is(attributes!(C.Port.third)[0] == output));
static assert(is(attributes!(C.Port.third)[1] == reg));
static assert(attributes!(C.Port.fourth).length == 4);
static assert(is(attributes!(C.Port.fourth)[3] == undefinedValue));
static assert(is(attributes!(C.Port.fifth)[0] == output));
static assert(is(attributes!(C.Port.input)[0] == .input));
static assert(is(attributes!(C.Port.output)[0] == .output));
static assert(is(typeof(C.Port.another) == Value) && !is(typeof(C.Port.extra)));
static assert(is(typeof(Complete!(Value, true).Port.extra) == Value));
static assert(attributes!(C.a).length == 2 && attributes!(C.b).length == 1);
static assert(attributes!(C.c).length == 2);
// The members of the library are added after `static if` was evaluated.
static assert(C.portCount == 9 && Complete!(Value, true).portCount == 8);

static assert(attributes!(C).length == 3 && is(attributes!C[0] == component));
static assert(attributes!C[1] == externalName("external"));
static assert(attributes!Named[0] == externalName(null));

mixin("@component class Mixed { @port struct { @input Value a; } }");
static assert(is(typeof(Mixed.port.a) == Value));

// It does not matter how the attributes are imported.
@(daiku.core.attribute.component) class Qualified
{
    @(daiku.core.attribute.port) struct
    {
        @(daiku.core.attribute.input) Value a;
    }
}

template Renamed()
{
    import daiku.core.attribute : block = component, connector = port, sink = input;

    @block class Renamed
    {
        @connector struct
        {
            @sink Value a;
        }
    }
}

alias block = component;

@block class Aliased
{
}

static assert(is(Aliased : Component));
static assert(is(Qualified : Component) && is(typeof(Qualified.port.a) == Value));
static assert(is(Renamed!() : Component) && is(typeof(Renamed!().port.a) == Value));

// An attribute can be used for several components.
@component
{
    class First
    {
    }

    class Second
    {
    }
}

static assert(is(First : Component) && is(Second : Component));

// The names refer to the attributes, although the component has fields with the same names.
@component class Names
{
    @port struct
    {
        @input Value input;
        @output Value output;
    }

    @port struct Nested
    {
        @input Value a;
    }

    @reg Value component;
}

static assert(is(attributes!(Names.Port.output)[0] == output));
static assert(is(attributes!(Names.Nested.a)[0] == input));

void main()
{
    // Components in functions do not need a context.
    @component class Local
    {
        @port struct
        {
            @input Value a;
        }
    }
    static assert(!__traits(isNested, Local));
    auto local = new Local();
    // The ports can be used like the members of the component.
    assert(created == ["Local"]);
    local.a = Value("x");
    assert(local.port.a.text == "x");
    printf("Success\n");
}

// REQUIRED_ARGS: -Icompilable/imports

// Attributes with the same names as the ones of Daiku can be used, even if both are imported.
import daiku.core.attribute;

struct component
{
}

struct port
{
    int number;
}

struct input
{
}

@component struct Position
{
    int x;
}

@port class Harbor
{
    @port @input int ship;
}

@component int variable;

class Outer
{
    @component struct
    {
        int a;
    }
}

void function_(@port int parameter)
{
}

static assert(is(Harbor == class) && !is(typeof(Harbor.port)));
static assert(__traits(getAttributes, Position).length == 1);
static assert(__traits(getAttributes, Harbor.ship).length == 2);
static assert(is(__traits(getAttributes, Harbor.ship)[1] == input));
static assert(is(typeof(Outer.a) == int));

// This module can still use the attributes of Daiku.
@(daiku.core.attribute.component) class Real
{
    @(daiku.core.attribute.port) struct
    {
        @(daiku.core.attribute.input) int a;
    }
}

static assert(is(typeof(Real.port.a) == int));

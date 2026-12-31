/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports

If an argument has a destructor and a later one can throw an exception, the front end evaluates the
arguments before the call and replaces them by variables. The checks have to use the original arguments.
*/
import daiku.core.component;
import imports.hardware;

@logic Destructible helper(int number, Destructible a, Destructible b)
{
    return b;
}

@port struct Pins
{
    @output Destructible tx;
}

@component class Child
{
    @port struct
    {
        @input Destructible a;
        @output Destructible b;
        @input Destructible c;
    }
}

@component class Top
{
    @port struct
    {
        @input Destructible a;
        @output Destructible b;
        @output Destructible c;
        @output Destructible[2] list;
        @output Pins pins;
    }

    Child child;

    @logic void update()
    {
        // The output is passed by reference between two inputs.
        child.connectMixed(port.a, port.b, mightThrow(port.a));
        child.connectMixed(port.a, port.pins.tx, mightThrow(port.a));
        child.connectMixed(port.a, port.list[1], mightThrow(port.a));

        // A constant before other arguments
        port.c = helper(5, port.a, mightThrow(port.a));
    }
}

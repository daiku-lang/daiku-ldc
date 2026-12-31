/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_checker.d(82): Error: parameter `a` of a `@logic` function must be passed by value
fail_compilation/hdl_checker.d(82): Error: parameter `b` of a `@logic` function must be passed by value
fail_compilation/hdl_checker.d(102): Error: a loop in a `@logic` function must be a `static foreach`
fail_compilation/hdl_checker.d(104): Error: a loop in a `@logic` function must be a `static foreach`
fail_compilation/hdl_checker.d(105): Error: the condition `global` is neither a hardware value nor known at compile time
fail_compilation/hdl_checker.d(106): Error: `switch` on an ordinary value is not possible in a `@logic` function
fail_compilation/hdl_checker.d(110): Error: `throw` is not possible in a `@logic` function
fail_compilation/hdl_checker.d(116): Error: `constant` is not a hardware value, so it can not be modified in a `@logic` function
fail_compilation/hdl_checker.d(117): Error: `constant` is not a hardware value, so it can not be modified in a `@logic` function
fail_compilation/hdl_checker.d(118): Error: the value of variable `variable` is neither a hardware value nor known at compile time
fail_compilation/hdl_checker.d(119): Error: a `@logic` function can not contain the static variable `persistent`
fail_compilation/hdl_checker.d(120): Error: a `@logic` function can only create components, not `hdl_checker.Ordinary`
fail_compilation/hdl_checker.d(121): Error: argument `global` of `takesInt` is neither a hardware value nor a component, and is not known at compile time
fail_compilation/hdl_checker.d(122): Error: `returnsInt` returns a value of type `int`. A `@logic` function can only use hardware values, components and compile-time values
fail_compilation/hdl_checker.d(122): Error: the value of variable `returned` is neither a hardware value nor known at compile time
fail_compilation/hdl_checker.d(123): Error: `this.register` can not be passed by reference to `byReference`
fail_compilation/hdl_checker.d(124): Error: the condition `global` is neither a hardware value nor known at compile time
fail_compilation/hdl_checker.d(125): Error: `bundle` has the type of a port. Such a type can only be used in `port`
fail_compilation/hdl_checker.d(127): Error: the child `this.child` can not depend on a hardware value
fail_compilation/hdl_checker.d(132): Error: output `this.port.b` can not be read
fail_compilation/hdl_checker.d(133): Error: output `this.port.sink.data` can not be read
fail_compilation/hdl_checker.d(134): Error: output `this.port.source.ready` can not be read
fail_compilation/hdl_checker.d(135): Error: `this.child.port.a` is an input of a child, so it can not be read
fail_compilation/hdl_checker.d(179): Error: input `this.port.a` can not be assigned
fail_compilation/hdl_checker.d(180): Error: input `this.port.a` can not be assigned
fail_compilation/hdl_checker.d(181): Error: input `this.port.list[1]` can not be assigned
fail_compilation/hdl_checker.d(182): Error: input `this.port.source.data` can not be assigned
fail_compilation/hdl_checker.d(183): Error: input `this.port.sink.ready` can not be assigned
fail_compilation/hdl_checker.d(184): Error: `this.child.port.b` is an output of a child, so it can not be assigned
fail_compilation/hdl_checker.d(186): Error: input `this.port.a` can not be assigned
fail_compilation/hdl_checker.d(225): Error: `this.register` can not be passed by reference to `mixedReference`
fail_compilation/hdl_checker.d(226): Error: argument `global` of `takesNumber` is neither a hardware value nor a component, and is not known at compile time
fail_compilation/hdl_checker.d(227): Error: output `this.port.b` can not be read
fail_compilation/hdl_checker.d(228): Error: output `this.port.b` can not be read
fail_compilation/hdl_checker.d(229): Error: output `this.port.b` can not be read
---
*/
import daiku.core.component;
import imports.hardware;

__gshared int global;

void takesInt(int)
{
}

int returnsInt(Bool)
{
    return 0;
}

void byReference(ref Value)
{
}

class Ordinary
{
}

@port struct Stream
{
    @output Value data;
    @input Bool ready;

    // Functions of a bundle can read all signals.
    @logic Bool both() => ready && data;
}

@component class Child
{
    @port struct
    {
        @input Value a;
        @output Value b;
    }
}

@logic void parameters(ref Value a, out Value b)
{
}

@component class Rejected
{
    @port struct
    {
        @input Value a;
        @output Value b;
        @output @reg Value c;
        @input Stream source;
        @output Stream sink;
    }

    @reg Value register;
    Child child;

    @logic void statements(Value a)
    {
        foreach (i; 0 .. 3)
            note("loop");
        while (global) {}
        if (global) {}
        switch (global)
        {
            default:
        }
        throw new Exception("message");
    }

    @logic void values(Bool a)
    {
        int constant = 5;
        constant = 6;
        constant++;
        int variable = global;
        static int persistent;
        auto created = new Ordinary();
        takesInt(global);
        auto returned = returnsInt(a);
        byReference(register);
        auto selected = global ? port.a : register;
        auto bundle = port.sink;
        if (a)
            child = new Child();
    }

    @logic void directions()
    {
        auto a = port.b;
        auto b = port.sink.data;
        auto c = port.source.ready;
        auto d = child.a;
    }

    // Everything in this function is valid.
    @logic void accepted()
    {
        port.b = port.a;
        port.b = port.c;
        port.source.ready = port.sink.ready;
        port.sink.data = port.source.data;
        port.sink = port.source;
        child.a = child.b;
        Bool both = port.sink.both();
        port.c = port.a;
        auto local = register;
        local = port.a;
        auto lambda = (Bool x) => x && local;
        local = lambda(port.sink.ready) ? port.a : register;
        note("text");
        auto created = new Child();
        created.a = local;
        child = created;
        child.connect(port.a, port.b, port.sink, register);
        enum size = 3;
        static foreach (i; 0 .. size)
            note(textOf(i));
    }
}

@component class Sinks
{
    @port struct
    {
        @input Value a;
        @input Value[2] list;
        @output Value[2] results;
        @input Stream source;
        @output Stream sink;
    }

    Child child;

    @logic void rejected()
    {
        port.a = child.b;
        port.a = void;
        port.list[1] = port.a;
        port.source.data = port.a;
        port.sink.ready = port.source.ready;
        child.b = port.a;
        if (port.sink.ready)
            port.a = child.b;
    }

    // Everything in this function is valid.
    @logic void accepted()
    {
        port.results[0] = port.list[1];
        port.results[1] = void;
        port.sink.data = port.a;
        port.source.ready = port.sink.ready;
        child.a = port.a;
        Value[2] local;
        local[0] = port.a;
    }
}

// The arguments of these calls are evaluated before the call, because the last one can throw.
void mixedReference(Destructible, ref Destructible, Destructible)
{
}

void takesNumber(int, Destructible, Destructible)
{
}

@component class Mixed
{
    @port struct
    {
        @input Destructible a;
        @output Destructible b;
        @output Destructible c;
    }

    @reg Destructible register;
    Child child;

    @logic void rejected()
    {
        mixedReference(port.a, register, mightThrow(port.a));
        takesNumber(global, port.a, mightThrow(port.a));
        child.connectMixed(port.b, port.c, mightThrow(port.a));
        child.connectMixed(port.a, port.c, mightThrow(port.b));
        child.connectMixed(port.a, port.c, port.b);
    }
}

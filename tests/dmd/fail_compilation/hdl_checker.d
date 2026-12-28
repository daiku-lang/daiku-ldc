/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_checker.d(70): Error: parameter `a` of a `@logic` function must be passed by value
fail_compilation/hdl_checker.d(70): Error: parameter `b` of a `@logic` function must be passed by value
fail_compilation/hdl_checker.d(90): Error: a loop in a `@logic` function must be a `static foreach`
fail_compilation/hdl_checker.d(92): Error: a loop in a `@logic` function must be a `static foreach`
fail_compilation/hdl_checker.d(93): Error: the condition `global` is neither a hardware value nor known at compile time
fail_compilation/hdl_checker.d(94): Error: `switch` on an ordinary value is not possible in a `@logic` function
fail_compilation/hdl_checker.d(98): Error: `throw` is not possible in a `@logic` function
fail_compilation/hdl_checker.d(104): Error: `constant` is not a hardware value, so it can not be modified in a `@logic` function
fail_compilation/hdl_checker.d(105): Error: `constant` is not a hardware value, so it can not be modified in a `@logic` function
fail_compilation/hdl_checker.d(106): Error: the value of variable `variable` is neither a hardware value nor known at compile time
fail_compilation/hdl_checker.d(107): Error: a `@logic` function can not contain the static variable `persistent`
fail_compilation/hdl_checker.d(108): Error: a `@logic` function can only create components, not `hdl_checker.Ordinary`
fail_compilation/hdl_checker.d(109): Error: argument `global` of `takesInt` is neither a hardware value nor a component, and is not known at compile time
fail_compilation/hdl_checker.d(110): Error: `returnsInt` returns a value of type `int`. A `@logic` function can only use hardware values, components and compile-time values
fail_compilation/hdl_checker.d(110): Error: the value of variable `returned` is neither a hardware value nor known at compile time
fail_compilation/hdl_checker.d(111): Error: `this.register` can not be passed by reference to `byReference`
fail_compilation/hdl_checker.d(112): Error: the condition `global` is neither a hardware value nor known at compile time
fail_compilation/hdl_checker.d(113): Error: `bundle` has the type of a port. Such a type can only be used in `port`
fail_compilation/hdl_checker.d(115): Error: the child `this.child` can not depend on a hardware value
fail_compilation/hdl_checker.d(120): Error: output `this.port.b` can not be read
fail_compilation/hdl_checker.d(121): Error: output `this.port.sink.data` can not be read
fail_compilation/hdl_checker.d(122): Error: output `this.port.source.ready` can not be read
fail_compilation/hdl_checker.d(123): Error: `this.child.port.a` is an input of a child, so it can not be read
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

/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_syntax.d(20): Error: port `b` needs a direction, either `@input` or `@output`
fail_compilation/hdl_syntax.d(22): Error: port `c` needs a direction, either `@input` or `@output`
fail_compilation/hdl_syntax.d(23): Error: port `d` needs a direction, either `@input` or `@output`
fail_compilation/hdl_syntax.d(28): Error: `@component` can only be used for a class, not for the struct `NotClass`
fail_compilation/hdl_syntax.d(32): Error: `@component` can only be used for a class, not for the interface `NotInterface`
fail_compilation/hdl_syntax.d(36): Error: `@port` can only be used for a struct, not for the class `NotStruct`
fail_compilation/hdl_syntax.d(42): Error: `@port struct` needs a name, unless it is the port of a component
---
*/
import daiku.core.component;
import imports.hardware;

@port struct Bundle
{
    @input Value a;
    Value b;
    static if (true)
        Value c;
    @(1) Value d;
    enum allowed = 1;
    static int alsoAllowed;
}

@component struct NotClass
{
}

@component interface NotInterface
{
}

@port class NotStruct
{
}

class Ordinary
{
    @port struct
    {
        @input Value a;
    }
}

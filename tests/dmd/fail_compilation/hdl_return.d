/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_return.d(16): Error: cannot implicitly convert expression `1` of type `int` to `string`
fail_compilation/hdl_return.d(24): Error: cannot implicitly convert expression `2` of type `int` to `string`
fail_compilation/hdl_return.d(30): Error: `return` needs a value of type `int`, not `void`
fail_compilation/hdl_return.d(37): Error: a function can not return by reference if `return` depends on a hardware value
---
*/
import imports.hardware;

@logic string wrongType(Bool a)
{
    if (a)
        return 1;
    return "2";
}

@logic string wrongLast(Bool a)
{
    if (a)
        return "1";
    return 2;
}

@logic int noValue(Bool a)
{
    if (a)
        return;
    return 2;
}

@logic ref int reference(Bool a, return ref int x)
{
    if (a)
        return x;
    return x;
}

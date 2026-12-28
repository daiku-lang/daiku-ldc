/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_control.d(19): Error: `if` can only depend on the hardware value `a` in a `@logic` function
fail_compilation/hdl_control.d(20): Error: `?:` can only depend on the hardware value `a` in a `@logic` function
fail_compilation/hdl_control.d(27): Error: `break` can not depend on a hardware value
fail_compilation/hdl_control.d(29): Error: `continue` can not depend on a hardware value
fail_compilation/hdl_control.d(31): Error: a variable can not be declared in the condition of a hardware `if`
fail_compilation/hdl_control.d(38): Error: `if` can only depend on the hardware value `b` in a `@logic` function
fail_compilation/hdl_control.d(43): Error: the condition of `if` has to be a `Bool`, but `a` is a `Value`
fail_compilation/hdl_control.d(44): Error: the condition of `?:` has to be a `Bool`, but `a` is a `Value`
---
*/
import imports.hardware;

void plain(Bool a, Bool b)
{
    if (a) {}
    auto c = a ? b : a;
}
@logic void jumps(Bool a)
{
    foreach (i; 0 .. 3)
    {
        if (a)
            break;
        if (a)
            continue;
    }
    if (auto x = a) {}
}
@logic void ordinary(int a)
{
    // Functions without the attribute are not affected by the caller.
    void nested(Bool b)
    {
        if (b) {}
    }
}
@logic void otherTypes(Value a, Bool[2] b)
{
    if (a) {}
    auto c = a ? b : b;
}

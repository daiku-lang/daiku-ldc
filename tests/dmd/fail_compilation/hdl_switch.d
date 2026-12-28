/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_switch.d(32): Error: `switch` needs a `default`, unless it is a `final switch`
fail_compilation/hdl_switch.d(39): Error: a `case` which depends on a hardware value must end with `break`
fail_compilation/hdl_switch.d(46): Error: a range of cases is not supported for hardware values
fail_compilation/hdl_switch.d(53): Error: a `case` which depends on a hardware value must end with `break`
fail_compilation/hdl_switch.d(60): Error: the type of `1` is `int`, but `final switch` needs a value of type `Value`
fail_compilation/hdl_switch.d(63): Error: `final switch` has no case for `hdl_switch.Kind.b`
fail_compilation/hdl_switch.d(72): Error: `final switch` already has a case for `Kind.a`
fail_compilation/hdl_switch.d(78): Error: `final switch` has no case for `hdl_switch.Kind.b`
fail_compilation/hdl_switch.d(86): Error: `final switch` only covers 2 of the 4 values of `Kind`
fail_compilation/hdl_switch.d(86):        add a `default` for all other values
fail_compilation/hdl_switch.d(92): Error: the `default` of this `final switch` can not be reached, as all values have a case
fail_compilation/hdl_switch.d(103): Error: the type of `5` is `int`, but `final switch` needs a value of type `Kind`
fail_compilation/hdl_switch.d(108): Error: `final switch` is not supported for values of type `Number!9`
fail_compilation/hdl_switch.d(117): Error: `break` can not depend on a hardware value
fail_compilation/hdl_switch.d(126): Error: `switch` can only depend on the hardware value `value` in a `@logic` function
---
*/
import imports.hardware;

enum Kind : Value
{
    a = Value("a"),
    b = Value("b"),
}

@logic void test(Value value, Kind kind, Number!9 number, Bool condition)
{
    switch (value)
    {
        case 1:
            break;
    }
    switch (value)
    {
        case 1:
            note("1");
        default:
            break;
    }
    switch (value)
    {
        case 1: .. case 4:
            break;
        default:
            break;
    }
    switch (value)
    {
        case 1:
            goto default;
        default:
            break;
    }
    final switch (value)
    {
        case 1:
            break;
    }
    final switch (kind)
    {
        case Kind.a:
            break;
    }
    final switch (kind)
    {
        case Kind.a:
            break;
        case Kind.a, Kind.b:
            break;
        default:
            break;
    }
    // Members need their own case even if there is a default.
    final switch (kind)
    {
        case Kind.a:
            break;
        default:
            break;
    }
    // Other values need a default.
    final switch (kind)
    {
        case Kind.a, Kind.b:
            break;
    }
    // The default can not be reached.
    final switch (kind)
    {
        case Kind.a, Kind.b:
            break;
        case cast(Kind) Value("c"), cast(Kind) Value("d"):
            break;
        default:
            break;
    }
    final switch (kind)
    {
        case 5:
            break;
        default:
            break;
    }
    final switch (number)
    {
        default:
            break;
    }
    switch (value)
    {
        case 1:
            if (condition)
                break;
            break;
        default:
            break;
    }
}

void plain(Value value)
{
    switch (value)
    {
        default:
            break;
    }
}

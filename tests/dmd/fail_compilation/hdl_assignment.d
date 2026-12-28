/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_assignment.d(14): Error: `= void` can only be assigned to a hardware value, not to `x` of type `int`
fail_compilation/hdl_assignment.d(15): Error: template `assign` is not callable using argument types `!()(Value[2], Value[3])`
---
*/
import imports.hardware;

@logic void assign(Value[2] a, Value[3] b)
{
    int x;
    x = void;
    a = b;
}

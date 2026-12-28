/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_assignment.d(12): Error: template `assign` is not callable using argument types `!()(Value[2], Value[3])`
---
*/
import imports.hardware;

@logic void assign(Value[2] a, Value[3] b)
{
    a = b;
}

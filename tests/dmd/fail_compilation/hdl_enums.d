/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_enums.d(14): Error: the number is not in the range
fail_compilation/hdl_enums.d(20): Error: `b` needs a value, as the value of `a` is not an integer
---
*/
import imports.hardware;

enum Small : Number!9
{
    a = 9,
    b,
}

enum Other : Number!9
{
    a = Number!9(1),
    b,
}

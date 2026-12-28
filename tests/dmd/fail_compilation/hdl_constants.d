/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_constants.d(40): Error: the number is not in the range
fail_compilation/hdl_constants.d(58): Error: the number is not in the range
fail_compilation/hdl_constants.d(59): Error: function `argument` is not callable using argument types `(int)`
fail_compilation/hdl_constants.d(59):        cannot pass argument `variable` of type `int` to parameter `Number!9 value`
fail_compilation/hdl_constants.d(38):        `hdl_constants.argument(Number!9 value)` declared here
fail_compilation/hdl_constants.d(60): Error: function `argument` is not callable using argument types `(bool)`
fail_compilation/hdl_constants.d(60):        cannot pass argument `true` of type `bool` to parameter `Number!9 value`
fail_compilation/hdl_constants.d(38):        `hdl_constants.argument(Number!9 value)` declared here
fail_compilation/hdl_constants.d(61): Error: function `argument` is not callable using argument types `(char)`
fail_compilation/hdl_constants.d(61):        cannot pass argument `'a'` of type `char` to parameter `Number!9 value`
fail_compilation/hdl_constants.d(38):        `hdl_constants.argument(Number!9 value)` declared here
fail_compilation/hdl_constants.d(62): Error: function `argument` is not callable using argument types `(double)`
fail_compilation/hdl_constants.d(62):        cannot pass argument `1.0` of type `double` to parameter `Number!9 value`
fail_compilation/hdl_constants.d(38):        `hdl_constants.argument(Number!9 value)` declared here
fail_compilation/hdl_constants.d(63): Error: function `truth` is not callable using argument types `(int)`
fail_compilation/hdl_constants.d(63):        cannot pass argument `1` of type `int` to parameter `Truth value`
fail_compilation/hdl_constants.d(43):        `hdl_constants.truth(Truth value)` declared here
fail_compilation/hdl_constants.d(64): Error: `hdl_constants.overloaded` called with argument types `(int)` matches multiple overloads after implicit conversions:
fail_compilation/hdl_constants.d(47):     `hdl_constants.overloaded(Number!9 __param_0)`
and:
fail_compilation/hdl_constants.d(51):     `hdl_constants.overloaded(Number!99 __param_0)`
fail_compilation/hdl_constants.d(66): Error: the number is not in the range
fail_compilation/hdl_constants.d(67): Error: the number is not in the range
fail_compilation/hdl_constants.d(68): Error: the number is not in the range
fail_compilation/hdl_constants.d(69): Error: the number is not in the range
fail_compilation/hdl_constants.d(70): Error: the number is not in the range
---
*/
import imports.hardware;

alias Small = Number!9;
alias Large = Number!99;

Small argument(Small value)
{
    return 10;
}

void truth(Truth value)
{
}

void overloaded(Small)
{
}

void overloaded(Large)
{
}

void main(string[] arguments)
{
    int variable = cast(int) arguments.length;
    argument(-1);
    argument(variable);
    argument(true);
    argument('a');
    argument(1.0);
    truth(1);
    overloaded(5);

    Small a = 11;
    a = 12;
    auto b = a + 13;
    auto c = a == 14;
    Small[2] d = [1, 15];
}

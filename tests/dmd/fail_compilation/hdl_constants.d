/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_constants.d(39): Error: the number is not in the range
fail_compilation/hdl_constants.d(57): Error: the number is not in the range
fail_compilation/hdl_constants.d(58): Error: function `argument` is not callable using argument types `(int)`
fail_compilation/hdl_constants.d(58):        cannot pass argument `variable` of type `int` to parameter `Number!9 value`
fail_compilation/hdl_constants.d(37):        `hdl_constants.argument(Number!9 value)` declared here
fail_compilation/hdl_constants.d(59): Error: function `argument` is not callable using argument types `(bool)`
fail_compilation/hdl_constants.d(59):        cannot pass argument `true` of type `bool` to parameter `Number!9 value`
fail_compilation/hdl_constants.d(37):        `hdl_constants.argument(Number!9 value)` declared here
fail_compilation/hdl_constants.d(60): Error: function `argument` is not callable using argument types `(char)`
fail_compilation/hdl_constants.d(60):        cannot pass argument `'a'` of type `char` to parameter `Number!9 value`
fail_compilation/hdl_constants.d(37):        `hdl_constants.argument(Number!9 value)` declared here
fail_compilation/hdl_constants.d(61): Error: function `argument` is not callable using argument types `(double)`
fail_compilation/hdl_constants.d(61):        cannot pass argument `1.0` of type `double` to parameter `Number!9 value`
fail_compilation/hdl_constants.d(37):        `hdl_constants.argument(Number!9 value)` declared here
fail_compilation/hdl_constants.d(62): Error: function `truth` is not callable using argument types `(int)`
fail_compilation/hdl_constants.d(62):        cannot pass argument `1` of type `int` to parameter `Truth value`
fail_compilation/hdl_constants.d(42):        `hdl_constants.truth(Truth value)` declared here
fail_compilation/hdl_constants.d(63): Error: `hdl_constants.overloaded` called with argument types `(int)` matches multiple overloads after implicit conversions:
fail_compilation/hdl_constants.d(46):     `hdl_constants.overloaded(Number!9 __param_0)`
and:
fail_compilation/hdl_constants.d(50):     `hdl_constants.overloaded(Number!99 __param_0)`
fail_compilation/hdl_constants.d(65): Error: the number is not in the range
fail_compilation/hdl_constants.d(66): Error: the number is not in the range
fail_compilation/hdl_constants.d(67): Error: the number is not in the range
fail_compilation/hdl_constants.d(68): Error: the number is not in the range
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
    Small[2] d = [1, 15];
}

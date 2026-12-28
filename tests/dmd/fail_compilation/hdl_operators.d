/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_operators.d(29): Error: `==` can not be used for the types `State` and `Mode`
fail_compilation/hdl_operators.d(30): Error: `==` can not be used for the types `State` and `Value`
fail_compilation/hdl_operators.d(31): Error: `!=` can not be used for the types `Value` and `State`
fail_compilation/hdl_operators.d(69): Error: left: only for Narrow
fail_compilation/hdl_operators.d(71): Error: right: only for Narrow
fail_compilation/hdl_operators.d(72): Error: no operator `<` for type `OnlyLeft`
fail_compilation/hdl_operators.d(58):        perhaps overload it with `int opCmp(int other) const {}`
---
*/
import imports.hardware;

enum State : Value
{
    idle = Value("idle"),
}

enum Mode : Value
{
    slow = Value("slow"),
}

void compare(State state, Mode mode, Value value)
{
    auto a = state == State.idle;
    auto b = state == mode;
    auto c = state == value;
    auto d = value != state;
}

struct Narrow
{
    int opHardwareBinary(string op, T)(T right)
    {
        static assert(is(T == Narrow), "left: only for Narrow");
        return 0;
    }

    int opHardwareBinaryRight(string op, T)(T left)
    {
        static assert(is(T == Narrow), "right: only for Narrow");
        return 0;
    }
}

struct Wide
{
    int opHardwareBinaryRight(string op, T)(T left)
    {
        static assert(is(T == Wide), "right: only for Wide");
        return 0;
    }
}

struct OnlyLeft
{
    int opHardwareBinary(string op, T)(T right)
    {
        return 0;
    }
}

void both(Narrow narrow, Wide wide, OnlyLeft onlyLeft, int number)
{
    // The error of the left operand is reported.
    auto a = narrow < wide;
    // There is only one possibility.
    auto b = number < narrow;
    auto c = number < onlyLeft;
}

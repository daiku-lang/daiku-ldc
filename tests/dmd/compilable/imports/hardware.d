/// Types and functions for the tests of hardware descriptions.
module imports.hardware;

public import daiku.core.attribute;
public import daiku.core.types;
import daiku.core.hooks : log;

/// A hardware type which can not be used as a condition.
@hardware struct Value
{
    enum uint width = 2;

    mixin Recorded;
}

void note(string text)
{
    log ~= text ~ ";";
}

/// Returns everything which was recorded by a function.
string record(scope void delegate() run)
{
    log = null;
    run();
    return log;
}

/// Hardware types which can be created from constants.
@hardware struct Number(int limit)
{
    long value;

    static Number opHardwareConstant(long value)
    {
        return Number(value);
    }

    static string opHardwareConstantCheck(long value)
    {
        return value < 0 || value > limit ? "the number is not in the range" : null;
    }

    Number opBinary(string op : "+")(Number other)
    {
        return Number(value + other.value);
    }

    bool opHardwareBinary(string op : "==")(Number other) const
    {
        return value == other.value;
    }
}

/// ditto
@hardware struct Truth
{
    bool value;

    static Truth opHardwareConstant(bool value)
    {
        return Truth(value);
    }
}

/// A hardware type with a destructor. The compiler evaluates such arguments before a call.
@hardware struct Destructible
{
    int value;

    this(ref return scope Destructible other)
    {
        value = other.value;
    }

    ~this()
    {
    }
}

/// Returns a value, but can throw an exception.
@logic Destructible mightThrow(Destructible value)
{
    return value;
}

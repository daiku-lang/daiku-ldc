/// A minimal hardware type which records all operations as text.
module daiku.core.types;

import daiku.core.attribute;

@hardware struct Bool
{
    enum uint width = 1;

    mixin Recorded;

    Bool opHardwareUnary(string op)() const
    {
        return Bool(op ~ text);
    }
}

mixin template Recorded()
{
    string text;

    Bool opHardwareBinary(string op, T)(T other, size_t line = __LINE__) const
    {
        enum isLogical = op == "&&" || op == "||";
        return Bool("(" ~ text ~ op ~ textOf(other) ~ (isLogical ? ")" : ")@" ~ textOf(line)));
    }

    Bool opHardwareBinaryRight(string op, T)(T other, size_t line = __LINE__) const
    {
        return Bool("(" ~ textOf(other) ~ op ~ text ~ ")@right" ~ textOf(line));
    }
}

string textOf(T)(T value)
{
    static if (is(typeof(value.text) : string))
        return value.text;
    else static if (is(T : bool))
        return value ? "true" : "false";
    else
    {
        string digits;
        for (long rest = value; digits.length == 0 || rest != 0; rest /= 10)
            digits = cast(char)('0' + rest % 10) ~ digits;
        return digits;
    }
}

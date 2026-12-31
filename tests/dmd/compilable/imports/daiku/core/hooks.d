/// Records the calls of all hooks.
module daiku.core.hooks;

import daiku.core.types;

string log;

void ifElse(Bool condition, scope void delegate() a, scope void delegate() b = null)
{
    log ~= "if " ~ condition.text ~ "{";
    a();
    log ~= "}";
    if (b !is null)
    {
        log ~= "{";
        b();
        log ~= "}";
    }
}

T select(T)(Bool condition, T a, T b)
{
    static if (is(typeof(a.text)))
        return T("(" ~ condition.text ~ "?" ~ a.text ~ ":" ~ b.text ~ ")");
    else
        return condition.text == "true" ? a : b;
}

void assign(T)(ref T sink, auto ref T source)
{
    log ~= T.stringof ~ "=;";
    static if (!is(T == enum))
        sink = source;
}

void assignUndefined(T)(ref T sink)
{
    log ~= T.stringof ~ "=void;";
}

void setName(T)(ref T variable, string name)
{
    log ~= T.stringof ~ " " ~ name ~ ";";
}

ReturnList!T createReturnList(T)()
{
    log ~= T.stringof ~ ":";
    return ReturnList!T();
}

struct ReturnList(T)
{
    static if (is(T == void))
    {
        void addReturn()
        {
            log ~= "return;";
        }

        void finish()
        {
            log ~= "finish;";
        }
    }
    else
    {
        T[] values;

        void addReturn(T value)
        {
            log ~= "return;";
            values ~= value;
        }

        T finish(T last)
        {
            log ~= "last;";
            return join(values ~ last);
        }

        T finish()
        {
            log ~= "finish;";
            return join(values);
        }

        static T join(T[] values)
        {
            T result;
            static if (is(typeof(result.text)))
            {
                foreach (value; values)
                    result.text ~= value.text;
            }
            return result;
        }
    }
}

struct undefinedValue
{
}

struct externalName
{
    string name;
}

string[] created;

struct Definition
{
}

mixin template ComponentMembers()
{
    this(string file = __FILE__)
    {
        imported!"daiku.core.hooks".created ~= typeof(this).stringof;
    }

    this(imported!"daiku.core.hooks".Definition)
    {
    }

    static if (is(typeof(this).Port == struct))
    {
        // The ports are already known.
        enum portCount = typeof(this).Port.tupleof.length;

        final void connect(T...)(ref T ports)
        {
        }

        // Inputs are passed by value, and outputs by reference.
        final void connectMixed(A, B, C)(A first, ref B output, C last)
        {
        }
    }
}

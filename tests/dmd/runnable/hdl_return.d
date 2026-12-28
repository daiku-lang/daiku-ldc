/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
EXTRA_SOURCES: ../compilable/imports/hardware.d ../compilable/imports/daiku/core/hooks.d ../compilable/imports/daiku/core/types.d
RUN_OUTPUT:
---
Success
---
*/
import core.stdc.stdio : printf;
import daiku.core.hooks : log;
import imports.hardware;

Value join(Value a, Value b)
{
    return Value(a.text ~ b.text);
}

@logic Value simple(Bool a, Bool b)
{
    if (a)
        return Value("1");
    Value local = Value("2");
    if (b)
    {
        local = Value("3");
        if (a)
            return local;
    }
    return local;
}

@logic auto inferred(Bool a)
{
    if (a)
        return Value("1");
    else
        return Value("2");
}

@logic void nothing(Bool a)
{
    if (a)
        return;
    note("after");
}

@logic Value generic(T)(T a)
{
    static foreach (i; 0 .. 2)
    {
        if (a)
            return i == 0 ? Value("x") : Value("y");
    }
    return Value("z");
}

struct Member
{
    Value value = Value("m");

    @logic Value get(Bool a)
    {
        if (a)
            return value;
        return join(value, Value("2"));
    }
}

// The lambda is a function of its own.
@logic Value lambda(Bool a)
{
    auto inner = (Bool b)
    {
        if (b)
            return Value("i");
        return Value("j");
    };
    return join(inner(a), Value("k"));
}

void main()
{
    auto a = Bool("a"), b = Bool("b");
    void check(Value result, string expected, string calls)
    {
        assert(result.text == expected && log == calls);
        log = null;
    }

    check(simple(a, b), "133", "Value:if a{return;}Value local;if b{Value=;if a{return;}}last;");
    check(inferred(a), "12", "Value:if a{return;}{return;}finish;");
    nothing(a);
    check(Value(), null, "void:if a{return;}after;finish;");
    check(generic(a), "xyz", "Value:if a{return;}if a{return;}last;");
    check(Member().get(a), "mm2", "Value:if a{return;}last;");
    check(lambda(a), "ijk", "Value:if a{return;}last;");
    printf("Success\n");
}

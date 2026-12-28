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

// Members without a value are numbered.
enum Kind : Number!9
{
    a,
    b,
    c = 7,
    d,
}

static assert(Kind.a.value == 0 && Kind.b.value == 1 && Kind.c.value == 7 && Kind.d.value == 8);
static assert(is(typeof(Kind.a) == Kind));

@logic void chain(Value value)
{
    // The first match wins, `default` is always last.
    switch (value)
    {
        case 1:
            note("one");
            break;
        default:
            note("default");
            break;
        case 2, 3:
        case 4:
        {
            note("many");
        }
        break;
        static foreach (i; 5 .. 7)
        {
            case i:
                note(textOf(i));
                break;
        }
        case 7:
            note("last");
    }
}

@logic void complete(Kinds kind)
{
    final switch (kind)
    {
        case Kinds.a:
            note("a");
            break;
        case Kinds.b, Kinds.c:
            note("b, c");
            break;
        case Kinds.d:
            note("d");
            break;
    }
}

enum Kinds : Value
{
    a = Value("a"),
    b = Value("b"),
    c = Value("c"),
    d = Value("d"),
}

// There are other values than the members.
enum Partial : Value
{
    a = Value("a"),
    b = Value("b"),
}

@logic void otherValues(Partial partial, Value value)
{
    final switch (partial)
    {
        default:
            note("default");
            break;
        case Partial.a:
            note("a");
            break;
        case Partial.b:
            note("b");
            break;
    }
    final switch (partial)
    {
        case Partial.a, Partial.b:
            break;
        case cast(Partial) Value("c"):
            note("c");
            break;
        case cast(Partial) Value("d"):
            note("d");
            break;
    }
    // This is also possible without an enum.
    final switch (value)
    {
        static foreach (text; ["0", "1", "2", "3"])
        {
            case Value(text):
                note(text);
                break;
        }
    }
}

// Switches on ordinary values are not modified.
int ordinary(int value)
{
    switch (value)
    {
        case 1:
            value++;
            goto case;
        case 2:
            return value;
        default:
            return 0;
    }
}

struct Vector
{
    string text;

    enum size_t opHardwareDollar = 8;

    string opHardwareIndex(uint index)() const
    {
        return text ~ "[" ~ textOf(index) ~ "]";
    }

    string opHardwareSlice(uint low, uint high)() const
    {
        return text ~ "[" ~ textOf(low) ~ ".." ~ textOf(high) ~ "]";
    }

    string opHardwareShift(string op, uint count)() const
    {
        return text ~ op ~ textOf(count);
    }
}

int twice(int value)
{
    return 2 * value;
}

void bits()
{
    auto x = Vector("x");
    enum two = 2;
    assert(x[0] == "x[0]" && x[$ - 1] == "x[7]" && x[twice(two)] == "x[4]");
    assert(x[0 .. two] == "x[0..2]" && x[1 .. $] == "x[1..8]");
    assert(x << 2 == "x<<2" && x >> two == "x>>2");
    static foreach (i; 0 .. 2)
        assert(x[i] == "x[" ~ textOf(long(i)) ~ "]");
}

size_t countOf(string text)
{
    size_t count;
    foreach (i; 0 .. log.length)
        count += log.length - i >= text.length && log[i .. i + text.length] == text;
    return count;
}

void main()
{
    assert(record({ chain(Value("x")); }) == "if (x==1)@30{one;}{if (((x==2)@36||(x==3)@36)||(x==4)@37){"
        ~ "many;}{if (x==5)@44{5;}{if (x==6)@44{6;}{if (x==7)@48{last;}{default;}}}}}");
    assert(record({ complete(Kinds.a); })
        == "if (a==a)@57{a;}{if ((a==b)@60||(a==c)@60){b, c;}{d;}}");
    // The last value does not need a comparison.
    log = null;
    otherValues(Partial.a, Value("x"));
    assert(countOf("==") == 2 + 3 + 3);
    assert(countOf("default;}}") == 1 && countOf("{d;}}") == 1 && countOf("{3;}}}") == 1);
    assert(ordinary(1) == 2 && ordinary(2) == 2 && ordinary(3) == 0);
    bits();
    printf("Success\n");
}

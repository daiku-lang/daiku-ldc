/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
EXTRA_SOURCES: ../compilable/imports/hardware.d ../compilable/imports/daiku/core/hooks.d ../compilable/imports/daiku/core/types.d
RUN_OUTPUT:
---
Success
---
*/
import core.stdc.stdio : printf;
import imports.hardware;

// Ordinary types which overload everything.
struct Ordinary
{
    int value;

    Ordinary opBinary(string op)(Ordinary other)
    {
        return Ordinary(100);
    }

    bool opEquals(Ordinary other) const
    {
        return value == other.value;
    }

    int opCmp(Ordinary other) const
    {
        return value - other.value;
    }

    bool opCast(T : bool)() const
    {
        return value != 0;
    }
}

enum Wrapped : Value
{
    a = Value("A"),
    b = Value("B"),
}

int evaluated;

bool count()
{
    evaluated++;
    return true;
}

// The operators are lowered in all functions.
void operators()
{
    auto a = Bool("a"), b = Bool("b");
    const c = Bool("c");
    assert((a == b).text == "(a==b)@57");
    assert((a != b).text == "(a!=b)@58");
    assert((a < b).text == "(a<b)@59");
    assert((a >= 7).text == "(a>=7)@60");
    assert((7 < a).text == "(7<a)@right61");
    assert((a == c).text == "(a==c)@62" && (c == a).text == "(c==a)@62");
    assert((Wrapped.a == Wrapped.b).text == "(A==B)@63");
    assert((!a).text == "!a");
    assert((!(a && b) || c).text == "(!(a&&b)||c)");
    assert((true && a).text == "(true&&a)@right66");

    // Both operands are evaluated.
    evaluated = 0;
    auto result = a || Bool(count() ? "x" : "y");
    assert(result.text == "(a||x)" && evaluated == 1);
}

void ordinary()
{
    auto a = Ordinary(1), b = Ordinary(2);
    assert(a != b && a < b && !(a == b) && (a ? true : false));
    assert(!Ordinary(0));
    evaluated = 0;
    assert(a || count());
    assert(evaluated == 0);
    static assert(is(typeof(a == b) == bool) && is(typeof(a < b) == bool));
}

@logic Value choose(Bool c, Value a, Value b)
{
    // Conditions of type `bool` are not changed.
    enum small = true;
    return c ? a : small ? b : a;
}

// Only accepts some types.
struct Left
{
    string opHardwareBinary(string op, T)(T right)
    {
        static assert(is(T == Left) || is(T == Both), "not supported");
        return "left" ~ op;
    }
}

struct Right
{
    string opHardwareBinaryRight(string op, T)(T left)
    {
        static assert(is(T == Left) || is(T == int) || is(T == Wrapped), "not supported");
        return op ~ "right";
    }
}

struct Both
{
    string opHardwareBinaryRight(string op, T)(T left)
    {
        return op ~ "both";
    }
}

string order;

T evaluate(T)(T value, string name)
{
    order ~= name;
    return value;
}

void rightOperands()
{
    Left left;
    Right right;
    Both both;
    int number;
    // The left operand has priority.
    assert((left < left) == "left<" && (left < both) == "left<");
    assert((left < right) == "<right" && (left && right) == "&&right");
    assert((number >= right) == ">=right" && (number == right) == "==right");
    static assert(!__traits(compiles, right < left));
    static assert(!__traits(compiles, right < number));
    static assert(!__traits(compiles, 1.5 < right));

    // The operands are evaluated from the left to the right.
    assert((evaluate(left, "a") < evaluate(right, "b")) == "<right" && order == "ab");
}

struct Member
{
    Bool name = Bool("m");

    @logic void run(Bool a, Bool b)
    {
        if (a)
            note("m");
        else if (name == a)
            note("name");
        else if (b)
            note("else if");
        else
        {
            static foreach (i; 1 .. 3)
                note(textOf(long(i)));
        }
    }

    @logic void generic(T)(T a)
    {
        static foreach (i; 0 .. 2)
        {
            if (a == i)
                note(T.stringof);
        }
    }
}

@logic auto lambda(Value a)
{
    auto pick = (Bool x) => x ? a : Value("n");
    return pick(Bool("l"));
}

void main()
{
    operators();
    ordinary();
    rightOperands();

    auto a = Bool("a"), b = Bool("b"), c = Value("c");
    assert(choose(a, Value("b"), c).text == "(a?b:c)");
    assert(record({ Member().run(a, b); }) == "if a{m;}{if (m==a)@153{name;}{if b{else if;}{1;2;}}}");
    assert(record({ Member().generic(c); })
        == "if (c==0)@168{Value;}if (c==1)@168{Value;}");
    assert(lambda(c).text == "(l?c:n)");

    printf("Success\n");
}

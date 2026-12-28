/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_bits.d(40): Error: an index must be known at compile time, but `variable` is not
fail_compilation/hdl_bits.d(41): Error: an index must be known at compile time, but `hardware` is not
fail_compilation/hdl_bits.d(42): Error: the bounds of a slice must be known at compile time, but `variable` is not
fail_compilation/hdl_bits.d(43): Error: an index can not be negative, but `-1` is `-1`
fail_compilation/hdl_bits.d(44): Error: the right operand of a shift must be known at compile time, but `variable` is not
fail_compilation/hdl_bits.d(45): Error: `x[1, 2]` needs one index or one slice
fail_compilation/hdl_bits.d(46): Error: single bits of `x` can not be assigned
fail_compilation/hdl_bits.d(48): Error: the range is not valid
fail_compilation/hdl_bits.d(49): Error: the range is not valid
fail_compilation/hdl_bits.d(51): Error: the range is not valid
---
*/
struct Vector
{
    enum size_t opHardwareDollar = 8;

    int opHardwareIndex(uint index)() const
    {
        return index;
    }

    int opHardwareSlice(uint low, uint high)() const
    {
        static assert(high <= opHardwareDollar, "the range is not valid");
        return low;
    }

    int opHardwareShift(string op, uint count)() const
    {
        return count;
    }
}

void test(Vector x, int variable, Vector hardware)
{
    auto a = x[variable];
    auto b = x[hardware];
    auto c = x[0 .. variable];
    auto d = x[-1];
    auto e = x << variable;
    auto f = x[1, 2];
    x[0] = 1;
    // Errors in the library are reported here, also if the same operation is used again.
    auto g = x[4 .. 9];
    auto h = x[4 .. 9];
    static assert(!__traits(compiles, x[4 .. 10]));
    auto i = x[4 .. 10];
}

/*
REQUIRED_ARGS: -Icompilable -Icompilable/imports
TEST_OUTPUT:
---
fail_compilation/hdl_bits.d(34): Error: an index must be known at compile time, but `variable` is not
fail_compilation/hdl_bits.d(35): Error: an index must be known at compile time, but `hardware` is not
fail_compilation/hdl_bits.d(36): Error: the bounds of a slice must be known at compile time, but `variable` is not
fail_compilation/hdl_bits.d(37): Error: an index can not be negative, but `-1` is `-1`
fail_compilation/hdl_bits.d(38): Error: `x[1, 2]` needs one index or one slice
fail_compilation/hdl_bits.d(39): Error: single bits of `x` can not be assigned
fail_compilation/hdl_bits.d(41): Error: the range is not valid
fail_compilation/hdl_bits.d(42): Error: the range is not valid
fail_compilation/hdl_bits.d(44): Error: the range is not valid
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
}

void test(Vector x, int variable, Vector hardware)
{
    auto a = x[variable];
    auto b = x[hardware];
    auto c = x[0 .. variable];
    auto d = x[-1];
    auto f = x[1, 2];
    x[0] = 1;
    // Errors in the library are reported here, also if the same operation is used again.
    auto g = x[4 .. 9];
    auto h = x[4 .. 9];
    static assert(!__traits(compiles, x[4 .. 10]));
    auto i = x[4 .. 10];
}

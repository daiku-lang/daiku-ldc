// PERMUTE_ARGS:
// REQUIRED_ARGS: -D -Dd${RESULTS_DIR}/compilable -o- compilable/extra-files/ddoc_private.ddoc
// POST_SCRIPT: compilable/extra-files/ddocAny-postscript.sh

/// The macro `DDOC_PRIVATE` is defined, so private declarations are documented.
module ddoc_private;

/// Public
int first;

/// Private variable
private int second;

/// ditto
private int third;

private
{
    /// Private function
    void function_(int a) {}

    /// Private enum
    enum Kind
    {
        /// Member
        a,
    }
}

private int withoutComment;

/// Class
class C
{
    /// Private member
    private int member;
}

/// Private template
private struct S(T)
{
    /// Field
    T field;
}

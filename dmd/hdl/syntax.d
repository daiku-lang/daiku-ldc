/**
 * Extensions of the syntax of D.
 *
 * There are only two of them: `extern(Verilog, "name")` is parsed by this module, and the
 * assignment `a = void;` directly by the parser. Everything else is expressed using attributes, see
 * `dmd.hdl.declarations`.
 */

module dmd.hdl.syntax;

/// Extension of the parser. Has to be mixed into the parser class.
mixin template HardwareSyntax(AST)
{
    /// Returns: Whether the current token starts `extern(Verilog)`.
    private bool isVerilogLinkage()
    {
        if (token.value != TOK.extern_)
            return false;
        auto t = peek(&token);
        if (t.value != TOK.leftParenthesis)
            return false;
        t = peek(t);
        return t.value == TOK.identifier && t.ident == Identifier.idPool("Verilog");
    }

    /**
     * Parse `extern(Verilog)` or `extern(Verilog, "name")`.
     *
     * Returns:
     * The attribute `imported!"daiku.core.hooks".externalName("name")`. Without a name, the
     * argument is null.
     */
    private AST.Expressions* parseVerilogLinkage()
    {
        const loc = token.loc;
        auto moduleName = new AST.Objects();
        moduleName.push(new AST.StringExp(loc, "daiku.core.hooks"));
        auto library = new AST.TemplateInstance(loc, Identifier.idPool("imported"), moduleName);
        auto callee = new AST.DotIdExp(loc, new AST.ScopeExp(loc, library),
            Identifier.idPool("externalName"));
        nextToken();
        nextToken();
        nextToken();
        AST.Expression name;
        if (token.value == TOK.comma)
        {
            nextToken();
            name = parseAssignExp();
        }
        else
            name = new AST.NullExp(loc);
        check(TOK.rightParenthesis);

        auto arguments = new AST.Expressions();
        arguments.push(name);
        auto result = new AST.Expressions();
        result.push(new AST.CallExp(loc, callee, arguments));
        return result;
    }
}

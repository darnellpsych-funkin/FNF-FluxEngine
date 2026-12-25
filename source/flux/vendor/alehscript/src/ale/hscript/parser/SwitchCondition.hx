package ale.hscript.parser;

typedef SwitchCondition = {
    conditions:Array<Expr>,
    ?guard:Expr, // Flux: case x if (y):
    body:Expr
}
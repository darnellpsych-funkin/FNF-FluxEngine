package ale.hscript.parser;

import ale.hscript.lexer.TokenType;

enum ExprType
{
    EVarDecl(id:String, value:Expr, access:Array<TokenType>, ?getter:Property, ?setter:Property, ?isFinal:Bool);
    EFunctionDecl(id:String, access:Array<TokenType>, value:Expr, overr:Bool);

    ETypedef(id:String, fields:Array<String>);
    EAlias(id:String, type:Expr);
    
    EVar(id:String);
    EField(object:Expr, property:String);
    ESafeField(object:Expr, property:String);
    EType(module:String);

    EArrayAccess(object:Expr, key:Expr);

    
    ECall(object:Expr, arguments:Array<Expr>);
    ENew(cls:Expr, args:Array<Expr>);

    
    EFunction(arguments:Array<FunctionArgument>, block:Expr, ?lambda:Bool);
    EBlock(exprs:Array<Expr>);


    EString(str:String);
    EInterpolatedString(parts:Array<Expr>);
    ENumber(num:Dynamic); // Flux: un Int si no tiene decimales

    EArray(members:Array<Expr>);
    EArrayComprehension(expr:Expr);
    EMap(members:Map<Expr, Expr>);
    EStructure(values:Map<String, Expr>);

    ERegex(value:EReg);

    ETrue;
    EFalse;
    ENull;

    EAssign(obj:Expr, value:Expr);


    EBinOp(op:TokenType, left:Expr, right:Expr);
    EPrefix(op:TokenType, left:Expr);
    EPostfix(op:TokenType, right:Expr);


    EIf(condition:Expr, expr:Expr, ?elseExpr:Expr, ?colon:Bool);

    EWhile(condition:Expr, expr:Expr);
    EDoWhile(condition:Expr, expr:Expr);

    EFor(indexId:String, iterId:String, iter:Expr, body:Expr);

    ESwitch(obj:Expr, cases:Array<SwitchCondition>, ?defaultExpr:Expr);

    ETry(body:Expr, catches:Array<Catch>);


    EReturn(value:Expr);
    EThrow(value:Expr);

    EContinue;
    EBreak;


    ECast(obj:Expr, ?type:Expr);


    EPackage(module:String);

    EImport(module:String, ?alias:String);
    EPackageImport(module:String);

    EUsing(module:Expr);


    EMetadata(id:String, args:Array<Expr>);

    EEof;


    EClassDecl(id:String, body:Array<Expr>, ?parent:Expr, implem:Array<Expr>);

    EInterfaceDecl(id:String, fields:Array<String>, ?parents:Array<Expr>);

    EThis;

    EExtendedConstructor(pre:Expr, superArgs:Array<Expr>, post:Expr, funcArgs:Array<FunctionArgument>);

    ESuperFieldCall(id:String, args:Array<Expr>);
    ESuperCall(args:Array<Expr>);

    EEnumDecl(id:String, values:Map<String, Int>);
}
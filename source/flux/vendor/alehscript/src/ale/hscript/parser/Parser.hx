package ale.hscript.parser;

import ale.hscript.lexer.TokenType;
import ale.hscript.lexer.Token;

import ale.hscript.errors.ErrorType;
import ale.hscript.errors.Error;

import ale.hscript.utils.Util;

import haxe.ds.StringMap;
import haxe.Exception;

class Parser
{
    final source:Array<Token>;

    final length:Int;

    public function new(source:Array<Token>)
    {
        this.source = source;

        length = source.length;

        initPrecedence();
    }


    public function parse():Array<Expr>
    {
        final result:Array<Expr> = [];

        while (index < length)
        {
            allowUsingsImports = allowTypes = true; // Flux: en un script los `import` y las clases pueden ir en cualquier parte

            final res:Expr = parseSemicolonStatement();
            
            if (res != null)
                result.push(res);
        }

        return result;
    }


    function requiresSemicolon(expr:ExprType):Null<Bool>
        return switch (expr)
        {
            case EExtendedConstructor(_, _, _), EClassDecl(_, _, _), EInterfaceDecl(_, _), EEnumDecl(_, _), EEof, ETypedef(_, _), EAlias(_, _), EMetadata(_, _), ESwitch(_, _, _), EIf(_, _, _, false), EWhile(_, _), EFor(_), EStructure(_), ETry(_, _), EBlock(_), EFunctionDecl(_, _):
                false;

            case EReturn(val), EVarDecl(_, val, _, _, _), EAssign(_, val), EFunction(_, val):
                val == null ? true : requiresSemicolon(val.type) ? true : null;

            default:
                true;
        }


    function parseSemicolonStatement():Expr
    {
        final res:Expr = parseStatement();

        if (res != null)
            semicolon(res.type);

        return res;
    }

    var allowPackage:Bool = true;
    var allowUsingsImports:Bool = true;
    var allowTypes:Bool = true;

    var allowThis:Bool = false;
    var allowSuper:Bool = false;

    var nextAccess:Array<TokenType> = [];
    var nextOverride:Bool = false;
    
    function parseStatement():Expr
    {
        final cur:Token = peek();

        if (allowPackage && match(TPackage))
        {
            allowPackage = false;

            final str:StringBuf = new StringBuf();

            while (!end() && !check(TSemicolon))
            {
                str.add(parseIdent());

                if (match(TDot))
                    str.add('.');
                else
                    break;
            }

            return fastExpr(EPackage(str.length > 0 ? str.toString() : null), cur);
        }

        allowPackage = false;

        if (allowUsingsImports)
            switch (cur.type)
            {
                case TImport:
                    advance();

                    final str:StringBuf = new StringBuf();

                    while (!end() && !check(TStar))
                    {
                        str.add(parseIdent());

                        if (match(TDot))
                        {
                            if (match(TStar))
                                return fastExpr(EPackageImport(str.toString()), cur);

                            str.add('.');
                        } else
                            break;
                    }

                    var alias:Null<String> = null;

                    if (match(TAs))
                        alias = parseIdent();

                    return fastExpr(EImport(str.toString(), alias), cur);

                case TUsing:
                    advance();
                    
                    return fastExpr(EUsing(parseType()), cur);

                default:
                    allowUsingsImports = false;
            }

        if (allowTypes)
            switch (cur.type)
            {
                case TTypedef:
                    advance();

                    final id:String = parseIdent();

                    expect(TEqual);

                    final pos:Int = index;
                        
                    try
                    {
                        allowTypes = true;

                        final type = parseType();

                        expect(TSemicolon);

                        return fastExpr(EAlias(id, type), cur);
                    } catch(_:Dynamic) {
                        try
                        {
                            index = pos;

                            final fields:Array<String> = [];

                            expect(TLBrace);

                            while (!end() && !check(TRBrace))
                            {
                                match(TQuestion);

                                fields.push(parseIdent());

                                parseOptionalType();

                                if (!match(TComma))
                                    break;
                            }

                            expect(TRBrace);

                            allowTypes = true;

                            return fastExpr(ETypedef(id, fields), cur);
                        } catch(_:Dynamic) {
                            index = pos;
                            
                            final fields:Array<String> = [];

                            expect(TLBrace);

                            while (!end() && !check(TRBrace))
                            {
                                switch (peek().type)
                                {
                                    case TAt:
                                        parseSemicolonStatement();

                                    case TVar:
                                        advance();

                                        fields.push(parseIdent());

                                        parseOptionalType();

                                        expect(TSemicolon);

                                    default:
                                        expected(TVar, peek());
                                }
                            }

                            expect(TRBrace);

                            allowTypes = true;

                            return fastExpr(ETypedef(id, fields), cur);
                        }
                    }

                case TClass:
                    allowTypes = false;

                    advance();

                    allowThis = true;

                    final id:String = parseIdent();

                    var parent:Expr = null;

                    var implem:Array<Expr> = [];

                    while (true)
                        switch (peek().type)
                        {
                            case TImplements:
                                advance();

                                implem.push(parseType());

                            case TExtends if (parent == null):
                                advance();

                                parent = parseType();

                                allowSuper = true;

                            default:
                                break;
                        }

                    expect(TLBrace);

                    var body:Array<Expr> = [];

                    while (!end() && !check(TRBrace))
                    {
                        final cur:Token = peek();

                        switch (cur.type)
                        {
                            case TVar, TFinal, TFunction, TPrivate, TPublic, TStatic, TOverride:
                                body.push(parseSemicolonStatement());

                            default:
                                error(EUnexpected(cur.type), cur);
                        }
                    }

                    expect(TRBrace);

                    allowSuper = false;

                    allowThis = false;

                    allowTypes = true;

                    return fastExpr(EClassDecl(id, body, parent, implem), cur);

                case TInterface:
                    allowTypes = false;
                    
                    advance();

                    final id = parseIdent();
                    
                    var parents:Array<Expr> = [];

                    while (match(TExtends))
                        parents.push(parseType());

                    expect(TLBrace);

                    final fields:Array<String> = [];

                    while (!end() && !check(TRBrace))
                    {
                        final cur = peek();

                        switch (cur.type)
                        {
                            case TPublic, TPrivate:
                                parsePrimitive();

                            case TFunction:
                                advance();

                                fields.push(parseIdent());

                                parseFunctionArguments();

                                expect(TColon);

                                parseType();

                                expect(TSemicolon);

                                nextAccess = [];

                            case TVar, TFinal:
                                advance();

                                fields.push(parseIdent());

                                expect(TColon);

                                parseType();

                                expect(TSemicolon);

                                nextAccess = [];

                            default:
                                error(EUnexpected(cur.type), cur);
                        }
                    }

                    expect(TRBrace);

                    allowTypes = true;

                    return fastExpr(EInterfaceDecl(id, fields, parents), cur);

                case TEnum:
                    allowTypes = false;

                    advance();

                    final id:String = parseIdent();

                    expect(TLBrace);

                    final values:Map<String, Int> = [];

                    while (!end() && !check(TRBrace))
                    {
                        final cur = peek();

                        values.set(parseIdent(), check(TLParen) ? parseFunctionArguments(false).length : 0);

                        expect(TSemicolon);
                    }

                    expect(TRBrace);

                    allowTypes = true;

                    return fastExpr(EEnumDecl(id, values), cur);

                default:
                    allowTypes = false;
            }

        return switch (cur.type)
        {
            case TVar, TFinal:
                advance();

                final id:String = parseIdent();

                var getter:Property = PDefault;
                var setter:Property = PDefault;

                if (cur.type == TVar)
                {
                    if (check(TLParen))
                    {
                        advance();

                        getter = expectProperty();

                        expect(TComma);

                        setter = expectProperty();

                        expect(TRParen);
                    }
                }

                parseOptionalType();

                final expr = fastExpr(EVarDecl(id, parseOptionalValue(), nextAccess, getter, setter, cur.type == TFinal), cur);

                nextAccess = [];

                expr;

            case TFunction:
                advance();

                switch (peek().type)
                {
                    case TNew if (allowSuper):
                        advance();

                        final args = parseFunctionArguments();

                        final pre:Array<Expr> = [];
                        final post:Array<Expr> = [];

                        var superCall:Array<Expr> = null;

                        final expectTR = match(TLBrace);

                        if (expectTR)
                        {
                            while (!end() && !check(TRBrace))
                            {
                                final i:Int = index;

                                switch (peek().type)
                                {
                                    case TSuper:
                                        advance();

                                        switch (peek().type)
                                        {
                                            case TLParen if (superCall == null):
                                                superCall = parseCallArguments();

                                                expect(TSemicolon);

                                            default:
                                                index = i;
                                        }

                                    default:
                                }

                                switch (peek().type)
                                {
                                    case TRBrace:

                                    default:
                                        if (superCall == null)
                                            pre.push(parseSemicolonStatement());
                                        else
                                            post.push(parseSemicolonStatement());
                                }
                            }
                        } else {
                            expect(TSuper);

                            superCall = parseCallArguments();

                            expect(TSemicolon);
                        }

                        if (expectTR)
                            expect(TRBrace);

                        if (superCall == null)
                            error(EMissingSuper, cur);

                        nextOverride = false;
                        nextAccess = [];

                        return fastExpr(EExtendedConstructor(fastExpr(EBlock(pre), cur), superCall, fastExpr(EBlock(post), cur), args), cur);

                    default:
                }

                final id:String = switch (advance().type)
                {
                    case TIdent(id):
                        id;

                    case TNew:
                        'new';

                    default:
                        expected(TVar, last());

                        null;
                }

                final args:Array<FunctionArgument> = parseFunctionArguments();

                parseOptionalType();

                final expr = fastExpr(EFunctionDecl(id, nextAccess, fastExpr(EFunction(args, parseBody()), cur), nextOverride), cur);

                nextOverride = false;
                nextAccess = [];

                expr;

            case TIf:
                parseIf(true);

            case TFor:
                parseFor(true);

            case TDo:
                parseDoWhile();

            case TWhile:
                parseWhile(true);

            case TUntyped:
                advance();

                parseStatement();

            case TTry:
                parseTry(true);
                
            case TThrow:
                advance();

                fastExpr(EThrow(parseExpr()), cur);

            case TEof:
                fastAdvanceExpr(EEof, cur);

            default:
                parseExpr();
        }
    }

    function parseExpr():Expr
        return parseBinary();

    function parseBinary(?minPrec:Int = 0):Expr
    {
        var left:Expr = parsePrefix();

        while (!end())
        {
            final start:Int = index;

            final op:Token = advance();
            var opType:TokenType = op.type;

            if (opType == TGreater)
                if (match(TGreater))
                {
                    opType = TDoubleGreater;

                    if (match(TGreater))
                    {
                        opType = TTripleGreater;

                        if (match(TEqual))
                            opType = TTripleGreaterEqual;
                    } else if (match(TEqual)) {
                        opType = TDoubleGreaterEqual;
                    }
                } else if (match(TEqual))
                {
                    opType = TGreaterEqual;
                }

            final info:Null<Precedence> = _precedenceMap[opType];

            if (info == null || info.value < minPrec)
            {
                index = start;

                break;
            }

            if (opType == TQuestion)
            {
                final ifTrue:Expr = parseBinary();

                expect(TColon);

                left = fastExprFromExpr(EIf(left, ifTrue, parseBinary(info.value), true), left);

                continue;
            }

            left = fastExprFromExpr(EBinOp(opType, left, parseBinary(info.right ? info.value : info.value + 1)), left);
        }
        
        return left;
    }

    function parsePrefix():Expr
    {
        switch (peek().type)
        {
            case TExclamation, TTilde, TMinus, TDoublePlus, TDoubleMinus:
                final op:Token = advance();

                return fastExpr(EPrefix(op.type, parsePrefix()), op);

            default:
                return parsePostfix();
        }
    }

    function parsePostfix():Expr
    {
        var expr:Expr = parsePrimitive();

        while (!end())
        {
            switch (peek().type)
            {
                case TDoublePlus, TDoubleMinus:
                    final op:Token = advance();

                    expr = fastExprFromExpr(EPostfix(op.type, expr), expr);

                case TLParen:
                    expr = fastExprFromExpr(ECall(expr, parseCallArguments()), expr);

                case TDot:
                    advance();
                    
                    expr = fastExprFromExpr(EField(expr, parseIdent()), expr);

                case TQuestionDot:
                    advance();

                    expr = fastExprFromExpr(ESafeField(expr, parseIdent()), expr);

                case TEqual:
                    advance();

                    expr = fastExprFromExpr(EAssign(expr, parseExpr()), expr);

                case TLBracket:
                    advance();

                    final key:Expr = parseExpr();

                    expect(TRBracket);

                    expr = fastExprFromExpr(EArrayAccess(expr, key), expr);

                default:
                    return expr;
            }
        }

        return expr;
    }

    function parsePrimitive():Expr
    {
        final cur:Token = peek();

        return switch (cur.type)
        {
            case TReturn:
                advance();

                var res:Expr = null;

                if (!check(TSemicolon))
                    res = parseExpr();

                fastExpr(EReturn(res), cur);

            case TSuper if (allowSuper):
                advance();
                
                expect(TDot);

                final id = parseIdent();

                fastExpr(ESuperFieldCall(id, parseCallArguments()), cur);
            
            case TAt:
                advance();
                
                final id:StringBuf = new StringBuf();

                if (match(TColon))
                    id.addChar(':'.code);

                id.add(parseIdent());

                final pos:Int = index;

                var args:Array<Expr> = null;

                try
                {
                    if (check(TLParen))
                        args = parseCallArguments();
                } catch(_:Dynamic) {
                    index = pos;
                }

                final token = peek();

                switch (token.type)
                {
                    case TEof:
                        error(EUnexpected(TEof), token);

                    default:
                }

                fastExpr(EMetadata(id.toString(), args), cur);

            case TThis: // Flux: fuera de una clase es el juego
                advance();

                fastExpr(EThis, cur);

            case TPublic, TStatic, TPrivate, TOverride:
                final access:Array<TokenType> = [];

                var over:Bool = false;

                while (true)
                {
                    switch (peek().type)
                    {
                        case TPublic if (!access.contains(TPublic)):
                            advance();

                            access.push(TPublic);

                        case TStatic if (!access.contains(TStatic)):
                            advance();

                            access.push(TStatic);

                        case TPrivate if (!access.contains(TPrivate)):
                            advance();

                            access.push(TPrivate);

                        case TOverride if (!over):
                            advance();

                            over = true;

                        default:
                            break;
                    }
                }

                final token = peek();
                
                nextOverride = over;
                nextAccess = access;

                switch (token.type)
                {
                    case TVar | TFinal if (!over):

                    case TFunction if (!over || allowSuper):

                    default:
                        error(EUnexpected(token.type), token);
                }

                null;

            case TTry:
                parseTry(false);

            case TBreak:
                fastAdvanceExpr(EBreak, cur);

            case TContinue:
                fastAdvanceExpr(EContinue, cur);

            case TSwitch:
                parseSwitch(cur);

            case TCast:
                advance();

                var res:Expr = if (check(TLParen))
                {
                    advance();

                    final obj:Expr = parseExpr();

                    expect(TComma);

                    final type:Expr = parseType();

                    expect(TRParen);

                    fastExpr(ECast(obj, type), cur);
                } else {
                    fastExpr(ECast(parseExpr()), cur);
                }

                res;

            case TUntyped:
                advance();

                parseExpr();

            case TLParen:
                final pos:Int = index;

                try
                {
                    advance();

                    final obj:Expr = parseExpr();

                    expect(TColon);

                    final type:Expr = parseType();

                    expect(TRParen);

                    if (check(TArrow))
                        throw null;

                    fastExpr(ECast(obj, type), cur);
                } catch(_:Dynamic) {
                    try
                    {
                        index = pos;

                        final args:Array<FunctionArgument> = parseFunctionArguments();

                        expect(TArrow);

                        fastExpr(EFunction(args, parseBody(false), true), cur);
                    } catch(_:Dynamic) {
                        index = pos;

                        advance();

                        final res:Expr = parseExpr();

                        expect(TRParen);

                        res;
                    }
                }
                
            case TIf:
                parseIf(false);

            case TFunction:
                advance();

                final args:Array<FunctionArgument> = parseFunctionArguments();

                parseOptionalType();

                nextOverride = false;
                nextAccess = [];

                fastExpr(EFunction(args, parseBody(false)), cur);
                
            case TNew:
                advance();

                lastMapKey = null;

                final type:Expr = parseType();

                fastExpr(ENew(mapType(type), parseCallArguments()), cur);

            case TLBrace:
                advance();

                final pos:Int = index;

                final res:ExprType = try
                {
                    final values:StringMap<Expr> = new StringMap<Expr>();

                    while (!end() && !check(TRBrace))
                    {
                        final key:String = switch (peek().type) // Flux: también {"clave": valor}
                        {
                            case TDoubleQuote:
                                parseQuotedKey();

                            default:
                                parseIdent();
                        }

                        expect(TColon);

                        values.set(key, parseExpr());

                        if (!match(TComma))
                            break;
                    }

                    EStructure(values);
                } catch(_:Dynamic) {
                    index = pos;

                    final exprs:Array<Expr> = [];

                    while (!end() && !check(TRBrace))
                        exprs.push(parseSemicolonStatement());

                    EBlock(exprs);
                }

                expect(TRBrace);

                fastExpr(res, cur);

            case TLBracket:
                advance();

                final prevCur:Token = peek();

                final prevVal:Expr = switch (prevCur.type)
                {
                    case TFor:
                        parseFor(false);

                    case TDo:
                        parseDoWhile();

                    case TWhile:
                        parseWhile(false);

                    default:
                        null;
                }

                if (prevVal != null)
                {
                    expect(TRBracket);

                    return fastExpr(EArrayComprehension(prevVal), prevCur);
                }

                final arrayMembers:Array<Expr> = [];
                final mapMembers:Map<Expr, Expr> = [];

                var mapStyle:Null<Bool> = null;

                while (!end() && !check(TRBracket))
                {
                    final left:Expr = parseExpr();

                    if (mapStyle == null)
                        mapStyle = check(TFatArrow);

                    if (mapStyle)
                    {
                        expect(TFatArrow);

                        mapMembers.set(left, parseExpr());
                    } else {
                        arrayMembers.push(left);
                    }

                    if (!match(TComma))
                        break;
                }

                expect(TRBracket);

                fastExpr(mapStyle ? EMap(mapMembers) : EArray(arrayMembers), cur);

            case TIdent(id):
                advance();

                if (check(TArrow))
                {
                    advance();

                    return fastExpr(EFunction([{id: id, value: null}], parseBody(false)), cur);
                }

                final typeRes:StringBuf = new StringBuf();

                typeRes.add(id);

                var res:Expr = fastExpr(EVar(id), cur);

                while (!end() && check(TDot))
                {
                    advance();

                    final newId:String = parseIdent();

                    typeRes.add('.' + newId);

                    final type:Dynamic = Type.resolveClass(typeRes.toString());

                    if (type == null)
                        res = fastExpr(EField(res, newId), cur);
                    else {
                        res = fastExpr(EType(typeRes.toString()), cur);

                        break;
                    }
                }

                res;

            case TString(str):
                fastAdvanceExpr(EString(str), cur);
            
            case TRegex(value):
                fastAdvanceExpr(ERegex(value), cur);

            case TSingleQuote:
                advance();

                var parts:Array<Expr> = [];

                while (!check(TSingleQuote))
                    if (match(TInterpolationStart))
                    {
                        parts.push(parseExpr());

                        expect(TInterpolationEnd);
                    } else {
                        parts.push(parseExpr());
                    }

                expect(TSingleQuote);

                fastExpr(
                    parts.length <= 0 ? EString('') :
                    switch (parts[0].type)
                    {
                        case EString(_) if (parts.length == 1):
                            parts[0].type;

                        default:
                            EInterpolatedString(parts);
                    },
                    cur
                );

            case TDoubleQuote:
                advance();

                final res:Expr = fastExpr(EString(
                    switch (advance().type)
                    {
                        case TString(str):
                            str;

                        default:
                            expected(TString(null), last());

                            null;
                    }),
                    cur
                );

                expect(TDoubleQuote);

                res;

            case TNumber(num):
                final whole:Int = Std.int(num); // Flux

                fastAdvanceExpr(ENumber(whole == num ? (whole : Dynamic) : num), cur);

            case TTrue:
                fastAdvanceExpr(ETrue, cur);

            case TFalse:
                fastAdvanceExpr(EFalse, cur);

            case TNull:
                fastAdvanceExpr(ENull, cur);

            default:
                error(EUnexpected(cur.type), cur);

                null;
        }
    }

    function parseTry(stmt:Bool):Expr
    {
        final cur:Token = advance();

        final body:Expr = parseBody(stmt);

        final catches:Array<Catch> = [];

        while (!end())
        {
            expect(TCatch);

            expect(TLParen);

            final arg:String = parseIdent();

            parseOptionalType();

            expect(TRParen);

            catches.push({
                argument: arg,
                body: parseBody(stmt)
            });

            if (!check(TCatch))
                break;
        }

        return fastExpr(ETry(body, catches), cur);
    }


    function parseFor(stmt:Bool):Expr
    {
        final cur:Token = advance();

        expect(TLParen);

        var indexId:String = null;
        var iterId:String = parseIdent();

        if (match(TFatArrow))
        {
            indexId = iterId;
            iterId = parseIdent();
        }

        expect(TIn);

        final iter = parseExpr();

        expect(TRParen);

        return fastExpr(
            EFor(indexId, iterId, iter, parseBody(stmt)),
            cur
        );
    }

    function parseWhile(stmt:Bool):Expr
    {
        final cur:Token = advance();

        expect(TLParen);

        final condition = parseExpr();

        expect(TRParen);

        return fastExpr(EWhile(condition, parseBody(stmt)), cur);
    }

    function parseDoWhile():Expr
    {
        final cur:Token = advance();

        final body = parseExpr();

        expect(TWhile);

        expect(TLParen);

        final condition = parseExpr();

        expect(TRParen);

        return fastExpr(EDoWhile(condition, body), cur);
    }

    function parseIf(stmt:Bool):Expr
    {
        final cur:Token = advance();

        expect(TLParen);

        final condition = parseExpr();

        expect(TRParen);

        final body = parseBody(stmt);

        var elseBody:Expr = null;

        if (match(TElse))
            elseBody = parseBody(stmt);

        return fastExpr(EIf(condition, body, elseBody, false), cur);
    }

    function parseSwitch(cur:Token):Expr
    {
        final cur:Token = advance();
        
        match(TLParen);

        final obj:Expr = parseExpr();

        match(TRParen);

        expect(TLBrace);

        var cases:Array<SwitchCondition> = [];

        var defaultExpr:Expr = null;

        while (!end() && !check(TRBrace))
        {
            var conditions:Array<Expr> = [];

            var guard:Expr = null; // Flux

            var isDefault:Bool = false;

            switch (peek().type)
            {
                case TCase:
                    advance();

                    while (!end())
                    {
                        conditions.push(parseExpr());

                        if (!match(TComma))
                            break;
                    }

                    if (match(TIf))
                        guard = parseExpr();

                case TIdent(val) if (val == 'default'):
                    advance();

                    isDefault = true;

                default:
                    expected(TCase, peek());
            }

            expect(TColon);

            final parts:Array<Expr> = [];

            while (!end() && !checkIdent('default') && !check(TCase) && !check(TRBrace))
                parts.push(parseSemicolonStatement());

            final res:Expr = fastExpr(EBlock(parts), cur);
            
            if (isDefault)
                defaultExpr = res;
            else
                cases.push({
                    conditions: conditions,
                    guard: guard,
                    body: res
                });
        }

        expect(TRBrace);

        return fastExpr(ESwitch(obj, cases, defaultExpr), cur);
    }


    function expectProperty():Property
        return switch (advance().type)
        {
            case TNull:
                PNull;

            case TIdent(id):
                switch (id)
                {
                    case 'set':
                        PSet;

                    case 'get':
                        PGet;

                    case 'default':
                        PDefault;

                    case 'never':
                        PNever;

                    default:
                        expected(TIdent('default'), last());

                        null;
                }

            default:
                expected(TIdent(null), last());

                null;
        }


    function parseBody(?stmt:Bool = true):Expr
    {
        var res:Expr = stmt ? parseSemicolonStatement() : parseExpr();

        if (!res.type.match(EBlock(_)))
            res = {
                type: EBlock([res]),
                line: res.line,
                column: res.column
            };

        return res;
    }

    
    function parseFunctionArguments(?allowValue:Bool):Array<FunctionArgument>
    {
        final result:Array<FunctionArgument> = [];

        expect(TLParen);

        while (!end() && !check(TRParen))
        {
            result.push(parseFunctionArgument(allowValue));

            if (!match(TComma))
                break;
        }

        expect(TRParen);

        return result;
    }

    function parseFunctionArgument(?allowValue:Bool = true):FunctionArgument
    {
        if (check(TQuestion))
            advance();

        final name:String = parseIdent();

        parseOptionalType();

        return {
            id: name,
            value: allowValue ? parseOptionalValue() : null
        };
    }
    

    function parseCallArguments():Array<Expr>
    {
        final result:Array<Expr> = [];

        expect(TLParen);

        while (!end() && !check(TRParen))
        {
            result.push(parseExpr());

            if (!match(TComma))
                break;
        }
        
        expect(TRParen);

        return result;
    }


    function parseOptionalType()
        if (check(TColon))
        {
            advance();

            lastMapKey = null;

            parseType();

            declaredMapKey = lastMapKey; // Flux
        }

    // Flux: qué clase de Map es (en C++ un ObjectMap no encuentra las claves de texto)
    var lastMapKey:String = null;
    var declaredMapKey:String = null;

    /** Flux: `new Map<String, Int>()`, `var a:Map<Int, String> = new Map();`... Sin nada, las claves son textos. */
    function mapType(type:Expr):Expr
        return switch (type?.type)
        {
            case EType('Map') | EType('haxe.ds.Map'):
                final key:String = lastMapKey ?? declaredMapKey;

                {
                    type: EType(switch (key)
                    {
                        case 'Int':
                            'haxe.ds.IntMap';

                        case null, 'String', 'Dynamic', 'Any', '':
                            'haxe.ds.StringMap';

                        default:
                            'haxe.ds.ObjectMap';
                    }),
                    line: type.line,
                    column: type.column
                };

            default:
                type;
        }

    /** Flux: `"clave"` en una estructura. */
    function parseQuotedKey():String
    {
        advance();

        final key:String = switch (peek().type)
        {
            case TString(str):
                advance();

                str;

            default:
                '';
        }

        expect(TDoubleQuote);

        return key;
    }

    function parseType():Expr
    {
        final module:StringBuf = new StringBuf();

        final token:Token = peek();

        switch (advance().type)
        {
            case TLBrace:
                while (!end() && !check(TRBrace))
                {
                    parseIdent();

                    parseOptionalType();

                    if (!match(TComma))
                        break;
                }

                expect(TRBrace);

            case TIdent(name):
                module.add(name);

                while (!end() && check(TDot))
                {
                    advance();

                    module.add('.' + parseIdent());
                }

            case TLParen:
                var count:Int = 0;

                while (!end() && !check(TRParen))
                {
                    if (count > 0 && advance().type != TComma)
                        expected(TComma, last());

                    parseType();

                    count++;
                }

                expect(TRParen);

                expect(TArrow);

                parseType();

            default:
                expected(TIdent(null), last());
        }

        switch (peek().type)
        {
            case TLess:
                advance();

                // Flux: el tipo de las claves de un Map
                final isMap:Bool = module.toString() == 'Map' || module.toString() == 'haxe.ds.Map';
                var key:String = null;

                while (!end() && !check(TGreater))
                {
                    final param:Expr = parseType();

                    if (key == null)
                        key = switch (param?.type)
                        {
                            case EType(id): id;
                            default: '';
                        };

                    if (!match(TComma))
                        break;
                }

                expect(TGreater);

                if (isMap)
                    lastMapKey = key;

            case TArrow:
                advance();

                parseType();

            default:
        }

        return fastExpr(EType(module.toString()), token);
    }

    function parseOptionalValue():Dynamic
    {
        if (check(TEqual))
        {
            advance();

            return parseExpr();
        }

        return null;
    }


    inline function fastExpr(type:ExprType, token:Token):Expr
        return {
            type: type,
            line: token.line,
            column: token.column
        };

    inline function fastExprFromExpr(type:ExprType, expr:Expr):Expr
        return {
            type: type,
            line: expr.line,
            column: expr.column
        };

    inline function fastAdvanceExpr(type:ExprType, token:Token):Expr
    {
        advance();

        return fastExpr(type, token);
    }


    inline function semicolon(type:ExprType):Null<Bool>
    {
        final res:Null<Bool> = requiresSemicolon(type);

        if (res == null)
            match(TSemicolon);
        else if (res)
            expect(TSemicolon);

        return res;
    }


    inline function error(type:ErrorType, ?got:Token)
    {
        got ??= peek();

        throw new Error(type, got.line, got.column);
    }

    inline function expected(type:TokenType, ?got:Token)
        error(EExpected(type, got == null ? peek().type : got.type));


    inline function expect(type:TokenType, ?got:Token)
        if (check(type))
            advance();
        else
            expected(type, got);

    function parseIdent():String
        return switch (advance().type)
        {
            case TIdent(id):
                id;

            default:
                expect(TIdent(null), last());

                null;
        }


    var index:Int = 0;

    inline function advance():Token
        return source[index++];

    inline function peek():Token
        return source[index];

    inline function last():Token
        return source[index - 1];

    inline function next():Token
        return source[index + 1];

    inline function end():Bool
        return index >= length;

    inline function check(type:TokenType):Bool
        return peek().type == type;

    inline function checkIdent(str:String):Bool
        return switch (peek().type)
        {
            case TIdent(id):
                id == str;

            default:
                false;
        }

    inline function match(type:TokenType):Bool
    {
        final res:Bool = peek().type == type;

        if (res)
            advance();

        return res;
    }


    var _precedenceCount:Int = 0;

    var _precedenceMap:Map<TokenType, Precedence> = [];

    function addPrecedence(types:Array<TokenType>, ?right:Bool = false)
    {
        for (type in types)
            _precedenceMap[type] = {
                value: _precedenceCount,
                right: right
            };

        _precedenceCount++;
    }

    function initPrecedence()
    {
        addPrecedence([
            TPercentEqual,
            TStarEqual,
            TSlashEqual,
            TPlusEqual,
            TMinusEqual,
            TDoubleLessEqual,
            TDoubleGreaterEqual,
            TTripleGreaterEqual,
            TAmpersandEqual,
            TPipeEqual,
            TCaretEqual,
            TDoubleQuestionEqual
        ], true);

        addPrecedence([TQuestion], true);

        addPrecedence([TDoubleQuestion]);

        addPrecedence([TDoublePipe]);

        addPrecedence([TDoubleAmpersand]);

        addPrecedence([TTripleDot]);

        addPrecedence([
            TIs,
            TDoubleEqual,
            TExclamationEqual,
            TLess,
            TLessEqual,
            TGreater,
            TGreaterEqual
        ]);

        addPrecedence([
            TAmpersand,
            TPipe,
            TCaret
        ]);

        addPrecedence([
            TDoubleLess,
            TDoubleGreater,
            TTripleGreater
        ]);

        addPrecedence([
            TPlus,
            TMinus
        ]);

        addPrecedence([
            TStar,
            TSlash
        ]);

        addPrecedence([
            TPercent
        ]);
    }
}
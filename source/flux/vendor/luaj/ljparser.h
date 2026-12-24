/*
** ljparser.h
** La sintaxis de LuaJ. Se incluye dentro de lparser.c (usa sus funciones)
** y solo trabaja con los scripts que se cargan con el dialecto
** LUAJ_SYNTAX o LUAJ_X (ver luaj.h).
*/


/* formas de salir de un 'try' (son bits, y tambien el valor que devuelve
   la funcion que tiene el cuerpo del 'try') */
#define JRETURN		1
#define JBREAK		2
#define JCONTINUE	4

/* bits de 'ls->jblock': palabras que terminan un bloque */
#define JB_SWITCH	1  /* 'case' y 'default' */
#define JB_TRY		2  /* 'catch' y 'finally' */

/* cantidad maxima de variables en 'local {a, b} = t' */
#define JMAXDESTRUCT	64


/*
** {======================================================================
** Mirar lo que sigue. Con la sintaxis de LuaJ todo el codigo esta en
** memoria, asi que se puede mirar sin leer ningun token.
** =======================================================================
*/

/*
** 's' esta en un '['. Si empieza un texto largo ([[...]] o [=[...]=])
** devuelve donde termina; si no, NULL.
*/
static const char *jskiplong (const char *s, const char *e) {
  size_t n = 0;
  for (s++; s < e && *s == '='; s++) n++;
  if (s >= e || *s != '[') return NULL;
  for (s++; s < e; s++) {
    if (*s == ']') {
      const char *p = s + 1;
      size_t m = 0;
      for (; p < e && *p == '='; p++) m++;
      if (m == n && p < e && *p == ']') return p + 1;
    }
  }
  return e;
}


/*
** Salta los espacios. Con 'lines' tambien los saltos de linea y los
** comentarios; sin 'lines', un comentario es como el fin de la linea.
*/
static const char *jskipblank (const char *s, const char *e, int lines) {
  while (s < e) {
    if (*s == '\n' || *s == '\r') {
      if (!lines) return e;
      s++;
    }
    else if (lisspace(cast_uchar(*s))) s++;
    else if (e - s >= 2 && s[0] == '-' && s[1] == '-') {
      const char *p = NULL;
      if (e - s >= 3 && s[2] == '[') p = jskiplong(s + 2, e);
      if (p != NULL) s = p;  /* comentario largo */
      else {
        if (!lines) return e;
        while (s < e && *s != '\n' && *s != '\r') s++;
      }
    }
    else if (e - s >= 2 && s[0] == '/' && s[1] == '*') {
      for (s += 2; s < e && !(e - s >= 2 && s[0] == '*' && s[1] == '/'); )
        s++;
      s = (e - s >= 2) ? s + 2 : e;
    }
    else break;
  }
  return s;
}


/*
** Salta una cadena, un comentario o un solo caracter.
*/
static const char *jskipunit (const char *s, const char *e) {
  const char *p;
  int c = *s;
  if (c == '"' || c == '\'' || c == '`') {
    for (s++; s < e && *s != c; ) {
      if (*s == '\\' && s + 1 < e) s += 2;
      else if (c == '`' && *s == '{') {  /* expresion dentro del texto */
        int depth = 1;
        for (s++; s < e && depth > 0; ) {
          if (*s == '{') depth++;
          else if (*s == '}') depth--;
          s = jskipunit(s, e);
        }
      }
      else s++;
    }
    return (s < e) ? s + 1 : e;
  }
  if (c == '[' && (p = jskiplong(s, e)) != NULL) return p;
  p = jskipblank(s, e, 1);
  return (p > s) ? p : s + 1;
}


/* parte de un nombre: una letra (de cualquier idioma), un numero o '_' */
#define jisnamechar(c)	(lislalnum(cast_uchar(c)) || cast_uchar(c) >= 0x80)


/*
** Los 3 caracteres que siguen al token actual sin contar los espacios
** ('\0' si no hay). Sin 'lines' solo mira en la misma linea.
*/
static void jahead (LexState *ls, char *c, int lines) {
  const char *e;
  const char *s = luaX_jhere(ls, &e);
  int i;
  s = jskipblank(s, e, lines);
  for (i = 0; i < 3; i++)
    c[i] = (s + i < e) ? s[i] : '\0';
}


/* es la flecha de 'x -> x * 2'? (tambien se puede escribir '=>') */
#define jisarrow(c)	(((c)[0] == '-' || (c)[0] == '=') && (c)[1] == '>')


/*
** El token actual es la palabra 'w'? (Las palabras de LuaJ no son
** reservadas: se pueden usar como nombres de variables y campos.)
*/
static int jisword (LexState *ls, const char *w) {
  return (ls->t.token == TK_NAME &&
          strcmp(getstr(ls->t.seminfo.ts), w) == 0);
}


/*
** El token actual es un nombre: lo que sigue en la linea muestra que se
** usa como variable ('x = 1', 'x.y', 'x(1)', 'x += 1'...)?
*/
static int jisused (LexState *ls, int paren) {
  char c[3];
  jahead(ls, c, 0);
  switch (c[0]) {
    case '=': case '.': case '[': case ':': case ',': case '+': case '*':
    case '/': case '%': case '^': case '&': case '|': case '<': case '>':
    case '?': case '"': case '\'': case '`': case '{':
      return 1;
    case '-': return (c[1] == '=' || c[1] == '>');
    case '(': return !paren;
    default: return 0;
  }
}


/* el token actual es la palabra 'w' y no se usa como una variable? */
static int jisstat (LexState *ls, const char *w, int paren) {
  return jisword(ls, w) && !jisused(ls, paren);
}


/* el token actual es la palabra 'w' y sigue un nombre en la misma linea? */
static int jisprefix (LexState *ls, const char *w) {
  char c[3];
  if (!jisword(ls, w)) return 0;
  jahead(ls, c, 0);
  return (jisnamechar(c[0]) && !lisdigit(cast_uchar(c[0])));
}


/*
** El token actual es un nombre que termina un bloque ('case', 'catch'...)?
*/
static int jblockend (LexState *ls) {
  if (ls->jblock & JB_SWITCH) {
    if (jisword(ls, "case")) {
      char c[3];
      jahead(ls, c, 0);
      if (!(c[0] == '=' && c[1] != '=')) return 1;
    }
    if (jisstat(ls, "default", 0)) return 1;
  }
  if (ls->jblock & JB_TRY)
    return jisstat(ls, "catch", 1) || jisstat(ls, "finally", 0);
  return 0;
}


/*
** El token actual es un '('. Mira hasta el ')' que lo cierra.
*/
static void jlookparams (LexState *ls, JParams *p) {
  const char *e;
  const char *s = luaX_jhere(ls, &e);
  const char *last = s;  /* donde empieza el ultimo parametro */
  int depth = 0;
  p->n = 1;
  p->hasdefault = p->isvararg = p->arrow = 0;
  while (s < e && !(depth == 0 && *s == ')')) {
    switch (*s) {
      case '(': case '{': depth++; s++; break;
      case '[':
        if (jskiplong(s, e) != NULL) s = jskipunit(s, e);
        else { depth++; s++; }
        break;
      case ')': case '}': case ']': depth--; s++; break;
      case ',':
        s++;
        if (depth == 0) { p->n++; last = s; }
        break;
      case '=':
        if (s + 1 < e && (s[1] == '=' || s[1] == '>')) s += 2;
        else {
          if (depth == 0) p->hasdefault = 1;
          s++;
        }
        break;
      case '<': case '>': case '~': case '!':  /* '<=' y otros */
        s += (s + 1 < e && s[1] == '=') ? 2 : 1;
        break;
      default: s = jskipunit(s, e);
    }
  }
  if (s >= e) return;  /* falta el ')' */
  last = jskipblank(last, e, 1);
  if (s - last >= 3 && last[0] == '.' && last[1] == '.' && last[2] == '.') {
    const char *name = last = jskipblank(last + 3, e, 1);
    while (last < s && jisnamechar(*last)) last++;
    if (!(last - name == 3 && memcmp(name, "end", 3) == 0) &&
        jskipblank(last, e, 1) == s)
      p->isvararg = 1;
  }
  s = jskipblank(s + 1, e, 0);
  p->arrow = (e - s >= 2 && jisarrow(s));
}

/* }====================================================================== */


/*
** Carga en el siguiente registro una funcion de la biblioteca de LuaJ
*/
static int jcodelib (FuncState *fs, int n) {
  int reg = fs->freereg;
  luaK_reserveregs(fs, 1);
  luaK_jlib(fs, reg, n);
  return reg;
}


/*
** Llama a la funcion del registro 'base' con los valores que estan en los
** registros siguientes
*/
static void jcodecall (FuncState *fs, int base, int nresults, int line) {
  luaK_codeABC(fs, OP_CALL, base, fs->freereg - base, nresults + 1);
  luaK_fixline(fs, line);
  fs->freereg = cast_byte(base);
  luaK_reserveregs(fs, nresults);
}


/*
** Lee una expresion y deja su valor en el siguiente registro
*/
static int jexp2next (LexState *ls) {
  expdesc e;
  expr(ls, &e);
  luaK_exp2nextreg(ls->fs, &e);
  return e.u.info;
}


static void jstring2next (LexState *ls, TString *s) {
  expdesc e;
  codestring(&e, s);
  luaK_exp2nextreg(ls->fs, &e);
}


/*
** Nombre de un campo: tambien puede ser una palabra reservada ('x.end')
*/
static TString *jfieldname (LexState *ls) {
  if (jsyntax(ls) && ls->t.token != TK_NAME) {
    TString *ts = luaX_jreserved(ls, ls->t.token);
    if (ts != NULL) {
      luaX_next(ls);
      return ts;
    }
  }
  return str_checkname(ls);
}


/*
** En una tabla: el token actual es el nombre de un campo ('x = 1')?
** Tambien se acepta 'x: 1', con un espacio despues de los dos puntos.
*/
static int jisfield (LexState *ls) {
  char c[3];
  if (ls->t.token != TK_NAME && (ls->t.token < FIRST_RESERVED ||
                                 ls->t.token >= FIRST_RESERVED + NUM_RESERVED))
    return 0;
  jahead(ls, c, 1);
  if (c[0] == '=') return (c[1] != '=' && c[1] != '>');
  return (c[0] == ':' && (c[1] == '\0' || lisspace(cast_uchar(c[1]))));
}


/*
** {======================================================================
** Expresiones
** =======================================================================
*/

/*
** if a then b elseif c then d else e
*/
static void jifexp (LexState *ls, expdesc *v) {
  FuncState *fs = ls->fs;
  int escape = NO_JUMP;  /* saltos al final */
  int reg;
  do {
    int exitf;
    luaX_next(ls);  /* salta 'if' o 'elseif' */
    exitf = cond(ls);
    checknext(ls, TK_THEN);
    reg = jexp2next(ls);
    luaK_concat(fs, &escape, luaK_jump(fs));
    luaK_patchtohere(fs, exitf);
    fs->freereg--;  /* el siguiente valor va en el mismo registro */
  } while (ls->t.token == TK_ELSEIF);
  checknext(ls, TK_ELSE);
  jexp2next(ls);
  luaK_patchtohere(fs, escape);
  init_exp(v, VNONRELOC, reg);
}


/*
** a ?? b: 'b' solo se usa si 'a' es nil
*/
static void jcoalesce (LexState *ls, expdesc *v) {
  FuncState *fs = ls->fs;
  int skip;
  luaX_next(ls);  /* salta '??' */
  luaK_exp2nextreg(fs, v);
  skip = luaK_jnil(fs, v->u.info, 0);
  fs->freereg--;  /* 'b' va en el mismo registro */
  subexpr(ls, v, 0);
  luaK_exp2nextreg(fs, v);
  luaK_patchtohere(fs, skip);
}


/*
** a ? b : c. Los dos puntos llevan un espacio antes, para no confundirlos
** con los de 'objeto:metodo()'.
*/
static void jternary (LexState *ls, expdesc *v) {
  FuncState *fs = ls->fs;
  lu_byte oldtern = ls->jtern;
  int escape;
  int reg;
  luaX_next(ls);  /* salta '?' */
  if (v->k == VNIL) v->k = VFALSE;
  luaK_goiftrue(fs, v);
  ls->jtern = 1;
  reg = jexp2next(ls);
  ls->jtern = oldtern;
  escape = luaK_jump(fs);
  luaK_patchtohere(fs, v->f);
  fs->freereg--;
  checknext(ls, ':');
  jexp2next(ls);
  luaK_patchtohere(fs, escape);
  init_exp(v, VNONRELOC, reg);
}


/*
** Lo que puede seguir a una expresion completa
*/
static void jexprtail (LexState *ls, expdesc *v) {
  while (ls->t.token == TK_COAL)
    jcoalesce(ls, v);
  if (ls->t.token == '?')
    jternary(ls, v);
}


/*
** `Puntos: {puntos} ({precision, "%.2f"}%)`
** El token actual es el primer pedazo (TK_TEXT).
*/
static void jtextexp (LexState *ls, expdesc *v) {
  FuncState *fs = ls->fs;
  int line = ls->linenumber;
  int base = jcodelib(fs, LUAJ_BTEXT);
  int more;
  do {
    TString *piece = ls->t.seminfo.ts;
    more = (ls->t.token == TK_TEXT);
    if (tsslen(piece) > 0)
      jstring2next(ls, piece);
    if (more) {
      int reg;
      luaX_next(ls);  /* salta el pedazo */
      reg = jexp2next(ls);
      if (testnext(ls, ',')) {  /* {valor, formato} */
        luaK_codeABC(fs, OP_MOVE, reg + 1, reg, 0);
        luaK_reserveregs(fs, 1);
        luaK_jlib(fs, reg, LUAJ_BFORMAT);
        jexp2next(ls);
        jcodecall(fs, reg, 1, line);
      }
      check(ls, /*{*/ '}');
      luaX_jtext(ls);  /* sigue el texto */
    }
  } while (more);
  luaX_next(ls);  /* salta el ultimo pedazo */
  jcodecall(fs, base, 1, line);
  init_exp(v, VNONRELOC, base);
}


/*
** Asignacion con operador: a += b, a ??= b, a++
** El token actual es el operador y 'var' es la variable.
*/
static void jcompound (LexState *ls, expdesc *var) {
  FuncState *fs = ls->fs;
  int line = ls->linenumber;
  int inc = (ls->t.token == TK_INC);
  int op = inc ? cast_int(OPR_ADD) : cast_int(ls->t.seminfo.i);
  lu_byte reg = fs->freereg;
  expdesc e;  /* valor actual de la variable */
  check_condition(ls, vkisvar(var->k), "syntax error");
  check_readonly(ls, var);
  luaX_next(ls);  /* salta el operador */
  e = *var;
  luaK_dischargevars(fs, &e);  /* lee la variable... */
  fs->freereg = reg;  /* ...sin soltar los registros de la tabla */
  if (op == JOP_COAL) {
    int skip = luaK_jnil(fs, luaK_exp2anyreg(fs, &e), 0);
    fs->freereg = reg;
    expr(ls, &e);
    luaK_setoneret(fs, &e);
    luaK_storevar(fs, var, &e);
    luaK_patchtohere(fs, skip);
  }
  else {
    expdesc e2;
    luaK_infix(fs, cast(BinOpr, op), &e);
    if (inc) {
      init_exp(&e2, VKINT, 0);
      e2.u.ival = 1;
    }
    else
      expr(ls, &e2);
    luaK_posfix(fs, cast(BinOpr, op), &e, &e2, line);
    luaK_storevar(fs, var, &e);
  }
}


/*
** Cuerpo de una funcion flecha. Puede ser un bloque ('do ... end'), una
** asignacion (() -> bf.alpha = 0) o una expresion, que es lo que devuelve.
*/
static void jarrowbody (LexState *ls, int line) {
  FuncState *fs = ls->fs;
  if (ls->t.token == TK_DO) {
    luaX_next(ls);  /* salta 'do' */
    statlist(ls);
    fs->f->lastlinedefined = ls->linenumber;
    check_match(ls, TK_END, TK_DO, line);
  }
  else {
    expdesc e;
    int isvar;
    expr(ls, &e);
    isvar = (vkisvar(e.k) && e.t == NO_JUMP && e.f == NO_JUMP);
    if (isvar && ls->t.token == '=') {
      expdesc e2;
      check_readonly(ls, &e);
      luaX_next(ls);
      expr(ls, &e2);
      luaK_setoneret(fs, &e2);
      luaK_storevar(fs, &e, &e2);
    }
    else if (isvar &&
             (ls->t.token == TK_OPASSIGN || ls->t.token == TK_INC))
      jcompound(ls, &e);
    else {
      int first = luaY_nvarstack(fs);
      int nret = 1;
      if (hasmultret(e.k)) {
        luaK_setmultret(fs, &e);
        if (e.k == VCALL) {
          SET_OPCODE(getinstruction(fs, &e), OP_TAILCALL);
          lua_assert(GETARG_A(getinstruction(fs, &e)) == luaY_nvarstack(fs));
        }
        nret = LUA_MULTRET;
      }
      else
        first = luaK_exp2anyreg(fs, &e);
      luaK_ret(fs, first, nret);
    }
    fs->freereg = luaY_nvarstack(fs);
    fs->f->lastlinedefined = ls->lastline;
  }
}


/*
** x -> exp        (a, b = 1) -> exp        -> exp
*/
static void jarrow (LexState *ls, expdesc *v, JParams *params) {
  FuncState new_fs;
  BlockCnt bl;
  int line = ls->linenumber;
  lu_byte oldblock = ls->jblock;
  lu_byte oldtern = ls->jtern;
  ls->jblock = ls->jtern = 0;
  new_fs.f = addprototype(ls);
  new_fs.f->linedefined = line;
  open_func(ls, &new_fs, &bl);
  if (ls->t.token == TK_NAME) {
    new_localvar(ls, str_checkname(ls));
    adjustlocalvars(ls, 1);
    new_fs.f->numparams = 1;
    luaK_reserveregs(&new_fs, 1);
  }
  else if (testnext(ls, '(')) {
    if (params->hasdefault) jparlist(ls, params);
    else parlist(ls);
    checknext(ls, ')');
  }
  checknext(ls, TK_ARROW);
  enterlevel(ls);
  ls->jtern = oldtern;  /* a ? x -> x : b */
  jarrowbody(ls, line);
  leavelevel(ls);
  codeclosure(ls, v);
  close_func(ls);
  ls->jblock = oldblock;
}


/*
** Expresiones que solo existen en LuaJ. Devuelve 0 si no es ninguna.
*/
static int jsimpleexp (LexState *ls, expdesc *v) {
  switch (ls->t.token) {
    case TK_NAME: {
      char c[3];
      jahead(ls, c, 1);
      if (jisarrow(c)) {
        jarrow(ls, v, NULL);
        return 1;
      }
      if (jisprefix(ls, "new")) {  /* new Clase(...): es Clase(...) */
        luaX_next(ls);
        suffixedexp(ls, v);
        return 1;
      }
      return 0;
    }
    case '(': {
      JParams params;
      jlookparams(ls, &params);
      if (params.arrow) jarrow(ls, v, &params);
      return params.arrow;
    }
    case TK_ARROW: {
      jarrow(ls, v, NULL);
      return 1;
    }
    case TK_IF: {
      jifexp(ls, v);
      return 1;
    }
    case TK_TEXT: {
      jtextexp(ls, v);
      return 1;
    }
    default: return 0;
  }
}


/*
** Parametros con valores por defecto: function f(a, b = 5, ...)
** El codigo de los valores va antes que el cuerpo de la funcion, y usa
** registros que estan despues de los de todos los parametros.
*/
static void jparlist (LexState *ls, JParams *p) {
  FuncState *fs = ls->fs;
  Proto *f = fs->f;
  int top = fs->nactvar + p->n + 1;
  int vararg = 0;
  if (p->isvararg)  /* tiene que ser la primera instruccion */
    luaK_codeABC(fs, OP_VARARGPREP, 0, 0, 0);
  luaK_checkstack(fs, top);
  do {
    if (ls->t.token == TK_DOTS) {
      vararg = 1;
      luaX_next(ls);  /* salta '...' */
      if (ls->t.token == TK_NAME)
        new_varkind(ls, str_checkname(ls), RDKVAVAR);
      else
        new_localvarliteral(ls, "(vararg table)");
    }
    else {
      int vidx = fs->nactvar;
      new_localvar(ls, str_checkname(ls));
      adjustlocalvars(ls, 1);
      if (testnext(ls, '=')) {
        expdesc var, e;
        int skip;
        fs->freereg = cast_byte(top);
        init_var(fs, &var, vidx);
        skip = luaK_jnil(fs, var.u.var.ridx, 0);
        expr(ls, &e);
        luaK_setoneret(fs, &e);
        luaK_storevar(fs, &var, &e);
        luaK_patchtohere(fs, skip);
      }
    }
  } while (!vararg && testnext(ls, ','));
  if (vararg != p->isvararg)
    luaX_syntaxerror(ls, "malformed list of parameters");
  f->numparams = cast_byte(fs->nactvar);
  if (vararg) {
    f->flag |= PF_VAHID;
    adjustlocalvars(ls, 1);
  }
  fs->freereg = 0;
  luaK_reserveregs(fs, fs->nactvar);
}

/* }====================================================================== */


/*
** {======================================================================
** Instrucciones
** =======================================================================
*/

/*
** Bucle mas cercano (en la misma funcion)
*/
static BlockCnt *jloop (FuncState *fs) {
  BlockCnt *bl = fs->bl;
  while (bl != NULL && !bl->isloop)
    bl = bl->previous;
  return bl;
}


static TString *jcontname (LexState *ls) {
  return luaX_newstring(ls, "(continue)", 10);
}


/*
** Pone el lugar al que salta 'continue', al final del cuerpo de un bucle
*/
static void jcontlabel (LexState *ls, BlockCnt *loop) {
  if (loop->jcont) {
    createlabel(ls, jcontname(ls), ls->lastline, 0);
    loop->jcont = 0;
  }
}


/*
** 'break' y 'continue'. El cuerpo de un 'try' es una funcion: si el bucle
** esta afuera, la funcion devuelve lo que hay que hacer.
*/
static void jleave (LexState *ls, int how, int line) {
  FuncState *fs = ls->fs;
  BlockCnt *bl = jloop(fs);
  if (bl != NULL) {
    if (how == JBREAK) {
      bl->isloop = 2;
      newgotoentry(ls, ls->brkn, line);
    }
    else {
      bl->jcont = 1;
      newgotoentry(ls, jcontname(ls), line);
    }
  }
  else {
    FuncState *f = fs;
    int reg = fs->freereg;
    while (bl == NULL && f->jtry != NULL) {
      f = f->prev;
      bl = jloop(f);
    }
    if (bl == NULL)
      luaK_semerror(ls, (how == JBREAK) ? "break outside loop"
                                        : "continue outside loop");
    *fs->jtry |= cast_byte(how);
    luaK_reserveregs(fs, 1);
    luaK_int(fs, reg, how);
    luaK_ret(fs, reg, 1);
  }
}


/*
** 'return' dentro de un 'try': la funcion devuelve JRETURN y los valores
*/
static void jretstat (LexState *ls) {
  FuncState *fs = ls->fs;
  int first = fs->freereg;
  int nret = 1;
  lua_assert(first == luaY_nvarstack(fs));
  *fs->jtry |= JRETURN;
  luaK_reserveregs(fs, 1);
  luaK_int(fs, first, JRETURN);
  if (!block_follow(ls, 1) && ls->t.token != ';') {
    expdesc e;
    explist(ls, &e);
    if (hasmultret(e.k)) {
      luaK_setmultret(fs, &e);
      nret = LUA_MULTRET;
    }
    else {
      luaK_exp2nextreg(fs, &e);
      nret = fs->freereg - first;
    }
  }
  luaK_ret(fs, first, nret);
  testnext(ls, ';');
}


static l_noret jnoend (LexState *ls, const char *what, int line) {
  luaX_syntaxerror(ls, luaO_pushfstring(ls->L,
                   "'end' expected (to close '%s' at line %d)", what, line));
}


static void jcheckend (LexState *ls, const char *what, int line) {
  if (!testnext(ls, TK_END)) jnoend(ls, what, line);
}


/*
** 'e' es (variable 'vidx' == valor)
*/
static void jcase (LexState *ls, int vidx, expdesc *e) {
  int line = ls->linenumber;
  expdesc e2;
  init_var(ls->fs, e, vidx);
  luaK_infix(ls->fs, OPR_EQ, e);
  expr(ls, &e2);
  luaK_posfix(ls->fs, OPR_EQ, e, &e2, line);
}


/*
** switch exp [do] {case exp {, exp} then bloque} [default bloque] end
*/
static void jswitchstat (LexState *ls, int line) {
  FuncState *fs = ls->fs;
  BlockCnt bl;
  int escape = NO_JUMP;
  int vidx;
  lu_byte oldblock = ls->jblock;
  luaX_next(ls);  /* salta 'switch' */
  enterblock(fs, &bl, 0);
  exp1(ls);
  vidx = fs->nactvar;
  new_localvarliteral(ls, "(switch)");
  adjustlocalvars(ls, 1);
  testnext(ls, TK_DO);
  ls->jblock |= JB_SWITCH;
  while (jisword(ls, "case")) {
    expdesc e;
    luaX_next(ls);  /* salta 'case' */
    jcase(ls, vidx, &e);
    while (testnext(ls, ',')) {
      expdesc e2;
      luaK_infix(fs, OPR_OR, &e);
      jcase(ls, vidx, &e2);
      luaK_posfix(fs, OPR_OR, &e, &e2, line);
    }
    luaK_goiftrue(fs, &e);
    checknext(ls, TK_THEN);
    block(ls);
    luaK_concat(fs, &escape, luaK_jump(fs));
    luaK_patchtohere(fs, e.f);
  }
  if (jisword(ls, "default")) {
    luaX_next(ls);  /* salta 'default' */
    if (!testnext(ls, TK_THEN)) testnext(ls, TK_DO);
    block(ls);
  }
  ls->jblock = oldblock;
  jcheckend(ls, "switch", line);
  luaK_patchtohere(fs, escape);
  leaveblock(fs);
}


/*
** Compila un bloque de un 'try' como una funcion, y la deja en el
** siguiente registro. 'errname' es la variable de 'catch' (o NULL).
*/
static void jtryblock (LexState *ls, int iscatch, TString *errname,
                       lu_byte *ways, int line) {
  FuncState new_fs;
  BlockCnt bl;
  expdesc e;
  int vararg = isvararg(ls->fs->f);
  new_fs.f = addprototype(ls);
  new_fs.f->linedefined = line;
  open_func(ls, &new_fs, &bl);
  new_fs.jtry = ways;
  if (iscatch) {
    if (errname != NULL) new_localvar(ls, errname);
    else new_localvarliteral(ls, "(error)");
    adjustlocalvars(ls, 1);
    new_fs.f->numparams = 1;
  }
  if (vararg) {  /* '...' es el de la funcion de afuera */
    setvararg(&new_fs);
    new_localvarliteral(ls, "(vararg table)");
    adjustlocalvars(ls, 1);
  }
  luaK_reserveregs(&new_fs, new_fs.nactvar);
  statlist(ls);
  new_fs.f->lastlinedefined = ls->linenumber;
  codeclosure(ls, &e);
  close_func(ls);
}


/*
** try bloque [catch [NOMBRE] bloque] [finally bloque] end
*/
static void jtrystat (LexState *ls, int line) {
  FuncState *fs = ls->fs;
  BlockCnt bl;
  lu_byte ways = 0;  /* formas de salir que usa el codigo de adentro */
  lu_byte oldblock = ls->jblock;
  int base, vidx, how;
  luaX_next(ls);  /* salta 'try' */
  testnext(ls, TK_DO);
  enterblock(fs, &bl, 0);
  ls->jblock |= JB_TRY;
  base = jcodelib(fs, LUAJ_BTRY);
  jtryblock(ls, 0, NULL, &ways, line);
  if (jisword(ls, "catch")) {
    int cline = ls->linenumber;
    TString *name = NULL;
    luaX_next(ls);
    if (ls->t.token == '(') {  /* catch (e) */
      luaX_next(ls);
      name = str_checkname(ls);
      checknext(ls, ')');
    }
    else if (ls->t.token == TK_NAME && ls->linenumber == cline &&
             !jblockend(ls) && !jisused(ls, 0))
      name = str_checkname(ls);
    if (!testnext(ls, TK_THEN)) testnext(ls, TK_DO);
    jtryblock(ls, 1, name, &ways, cline);
  }
  else {
    luaK_nil(fs, fs->freereg, 1);
    luaK_reserveregs(fs, 1);
  }
  if (jisword(ls, "finally")) {
    int fline = ls->linenumber;
    luaX_next(ls);
    testnext(ls, TK_DO);
    jtryblock(ls, 0, NULL, &ways, fline);
  }
  else {
    luaK_nil(fs, fs->freereg, 1);
    luaK_reserveregs(fs, 1);
  }
  ls->jblock = oldblock;
  jcheckend(ls, "try", line);
  if (isvararg(fs->f)) {  /* pasa tambien '...' */
    expdesc e;
    init_exp(&e, VVARARG,
             luaK_codeABC(fs, OP_VARARG, 0, fs->f->numparams, 1));
    luaK_setmultret(fs, &e);
    luaK_codeABC(fs, OP_CALL, base, 0, 3);
  }
  else
    luaK_codeABC(fs, OP_CALL, base, 4, 3);
  luaK_fixline(fs, line);
  /* los 2 resultados: que hay que hacer y los valores de 'return' */
  fs->freereg = cast_byte(base);
  vidx = fs->nactvar;
  new_localvarliteral(ls, "(try)");
  new_localvarliteral(ls, "(try)");
  adjustlocalvars(ls, 2);
  luaK_reserveregs(fs, 2);
  for (how = JRETURN; how <= JCONTINUE; how <<= 1) {
    if (ways & how) {
      expdesc e, k;
      init_var(fs, &e, vidx);
      luaK_infix(fs, OPR_EQ, &e);
      init_exp(&k, VKINT, 0);
      k.u.ival = how;
      luaK_posfix(fs, OPR_EQ, &e, &k, line);
      luaK_goiftrue(fs, &e);
      if (how != JRETURN)
        jleave(ls, how, line);
      else {  /* return unpack(valores) */
        int first = fs->freereg;
        int func;
        if (fs->jtry != NULL) {  /* este 'try' esta dentro de otro? */
          *fs->jtry |= JRETURN;
          luaK_reserveregs(fs, 1);
          luaK_int(fs, first, JRETURN);
        }
        func = jcodelib(fs, LUAJ_BUNPACK);
        luaK_codeABC(fs, OP_MOVE, fs->freereg, base + 1, 0);
        luaK_reserveregs(fs, 1);
        luaK_codeABC(fs, OP_CALL, func, 2, 0);
        luaK_ret(fs, first, LUA_MULTRET);
      }
      fs->freereg = luaY_nvarstack(fs);
      luaK_patchtohere(fs, e.f);
    }
  }
  leaveblock(fs);
}


/*
** import a.b.Clase [as Nombre]    es    local Clase = import("a.b.Clase")
*/
static void jimportstat (LexState *ls, int line) {
  FuncState *fs = ls->fs;
  TString *path, *name;
  int base;
  luaX_next(ls);  /* salta 'import' */
  path = name = str_checkname(ls);
  while (testnext(ls, '.')) {
    const char *s;
    name = jfieldname(ls);
    s = luaO_pushfstring(ls->L, "%s.%s", getstr(path), getstr(name));
    path = luaX_newstring(ls, s, strlen(s));
    ls->L->top.p--;  /* quita el texto de la pila */
  }
  if (jisword(ls, "as")) {
    luaX_next(ls);
    name = str_checkname(ls);
  }
  base = jcodelib(fs, LUAJ_BIMPORT);
  jstring2next(ls, path);
  jcodecall(fs, base, 1, line);
  new_localvar(ls, name);
  adjustlocalvars(ls, 1);
}


/*
** local {alpha, x = px} = objeto        local [a, b] = lista
*/
static void jdestruct (LexState *ls) {
  FuncState *fs = ls->fs;
  TString *keys[JMAXDESTRUCT];
  int line = ls->linenumber;
  int byname = (ls->t.token == '{' /*}*/);
  int close = byname ? /*{*/ '}' : ']';
  int n = 0;
  int tab = fs->nactvar;  /* la tabla queda en una variable oculta */
  int i;
  luaX_next(ls);  /* salta '{' o '[' */
  new_localvarliteral(ls, "(table)");
  do {
    TString *var;
    if (ls->t.token == close) break;
    luaY_checklimit(fs, n + 1, JMAXDESTRUCT, "variables");
    if (byname) {
      var = keys[n] = jfieldname(ls);
      if (testnext(ls, '=') || testnext(ls, ':'))  /* con otro nombre */
        var = str_checkname(ls);
    }
    else
      var = str_checkname(ls);
    new_localvar(ls, var);
    n++;
  } while (testnext(ls, ','));
  check_match(ls, close, byname ? '{' /*}*/ : '[', line);
  checknext(ls, '=');
  jexp2next(ls);
  adjustlocalvars(ls, 1);
  for (i = 0; i < n; i++) {
    expdesc e, k;
    init_var(fs, &e, tab);
    if (byname)
      codestring(&k, keys[i]);
    else {
      init_exp(&k, VKINT, 0);
      k.u.ival = i + 1;
    }
    luaK_exp2anyregup(fs, &e);
    luaK_indexed(fs, &e, &k);
    luaK_exp2nextreg(fs, &e);
  }
  adjustlocalvars(ls, n);
}


/*
** for i in a ... b do: desde 'a' hasta justo antes de 'b', como en HScript
** ('e' es la expresion 'a', que ya se leyo; el token actual es '...')
*/
static void jforrange (LexState *ls, TString *name, expdesc *e, int base,
                       int line) {
  FuncState *fs = ls->fs;
  expdesc last, one;
  new_localvarliteral(ls, "(for state)");
  new_localvarliteral(ls, "(for state)");
  new_varkind(ls, luaX_newstring(ls, "(for state)", 11), RDKCONST);
  luaK_exp2nextreg(fs, e);
  luaX_next(ls);  /* salta '...' */
  expr(ls, &last);
  luaK_infix(fs, OPR_SUB, &last);
  init_exp(&one, VKINT, 0);
  one.u.ival = 1;
  luaK_posfix(fs, OPR_SUB, &last, &one, line);
  luaK_exp2nextreg(fs, &last);
  luaK_int(fs, fs->freereg, 1);
  luaK_reserveregs(fs, 1);
  adjustlocalvars(ls, 2);
  forbody(ls, base, line, 1, 0, name);
}

/* }====================================================================== */


/*
** {======================================================================
** Clases (.luajx)
** =======================================================================
*/

/*
** Dentro de una clase: 'this' es 'self' y 'super' es la clase de la que
** se extiende. super(...) llama a su constructor y super.metodo(...) a uno
** de sus metodos, con el mismo 'self'.
*/
static int jclassword (LexState *ls, expdesc *v) {
  FuncState *fs = ls->fs;
  expdesc self, key;
  if (jisword(ls, "this")) {
    luaX_next(ls);
    buildvar(ls, luaX_newstring(ls, "self", 4), v);
    return 1;
  }
  if (!jisword(ls, "super")) return 0;
  buildvar(ls, ls->t.seminfo.ts, v);
  luaX_next(ls);
  if (ls->t.token == '(')
    codestring(&key, luaX_newstring(ls, "__new", 5));
  else if (ls->t.token == '.' || ls->t.token == ':') {
    luaX_next(ls);
    codestring(&key, jfieldname(ls));
  }
  else return 1;
  luaK_exp2anyregup(fs, v);
  luaK_indexed(fs, v, &key);
  if (ls->t.token == '(' || ls->t.token == '{' /*}*/ ||
      ls->t.token == TK_STRING || ls->t.token == TK_TEXT) {
    luaK_exp2nextreg(fs, v);
    buildvar(ls, luaX_newstring(ls, "self", 4), &self);
    luaK_exp2nextreg(fs, &self);
    funcargs(ls, v);
  }
  return 1;
}


/*
** Compila una expresion como 'function (self) return exp end', y deja la
** funcion en el siguiente registro
*/
static void jexpfunction (LexState *ls) {
  FuncState new_fs;
  BlockCnt bl;
  expdesc e;
  lu_byte oldblock = ls->jblock;
  ls->jblock = 0;
  new_fs.f = addprototype(ls);
  new_fs.f->linedefined = ls->linenumber;
  open_func(ls, &new_fs, &bl);
  new_localvarliteral(ls, "self");
  adjustlocalvars(ls, 1);
  new_fs.f->numparams = 1;
  luaK_reserveregs(&new_fs, 1);
  expr(ls, &e);
  luaK_ret(&new_fs, luaK_exp2anyreg(&new_fs, &e), 1);
  new_fs.freereg = luaY_nvarstack(&new_fs);
  new_fs.f->lastlinedefined = ls->lastline;
  codeclosure(ls, &e);
  close_func(ls);
  ls->jblock = oldblock;
}


/*
** El token actual es un valor fijo (un numero, un texto...) y no sigue
** nada mas en la expresion?
*/
static int jisconst (LexState *ls) {
  switch (ls->t.token) {
    case TK_INT: case TK_FLT: case TK_STRING:
    case TK_NIL: case TK_TRUE: case TK_FALSE: {
      char c[3];
      jahead(ls, c, 0);
      return (c[0] == '\0' || c[0] == ';' || c[0] == ',');
    }
    default: return 0;
  }
}


/*
** Un campo, un metodo o una propiedad de una clase. 'vidx' es la variable
** oculta que tiene la clase.
**
** [static] function NOMBRE cuerpo
** get NOMBRE cuerpo | get NOMBRE '->' exp | set NOMBRE cuerpo
** [static] NOMBRE ['=' exp]
*/
static void jmember (LexState *ls, int vidx) {
  static const char *const modifiers[] =
    {"static", "public", "private", "override", "inline", "var", "final",
     NULL};
  FuncState *fs = ls->fs;
  int line = ls->linenumber;
  int isstatic = 0;
  expdesc cls, e;
  int i;
  for (i = 0; modifiers[i] != NULL; ) {  /* salta 'public', 'var'... */
    if (jisprefix(ls, modifiers[i])) {
      if (i == 0) isstatic = 1;
      luaX_next(ls);
      i = 0;
    }
    else i++;
  }
  init_var(fs, &cls, vidx);
  if (testnext(ls, TK_FUNCTION)) {
    TString *name = jfieldname(ls);
    if (strcmp(getstr(name), "new") == 0)
      name = luaX_newstring(ls, "__new", 5);  /* el constructor */
    codestring(&e, name);
    luaK_indexed(fs, &cls, &e);
    body(ls, &e, !isstatic, line);
    luaK_storevar(fs, &cls, &e);
    luaK_fixline(fs, line);
  }
  else if (jisprefix(ls, "get") || jisprefix(ls, "set")) {
    int base = jcodelib(fs, LUAJ_BPROP);
    TString *what = ls->t.seminfo.ts;
    luaX_next(ls);
    luaK_exp2nextreg(fs, &cls);
    jstring2next(ls, what);
    jstring2next(ls, jfieldname(ls));
    if (testnext(ls, TK_ARROW)) jexpfunction(ls);
    else body(ls, &e, 1, line);
    jcodecall(fs, base, 0, line);
  }
  else {
    TString *name = jfieldname(ls);
    if (isstatic) {
      if (testnext(ls, '=')) {
        codestring(&e, name);
        luaK_indexed(fs, &cls, &e);
        expr(ls, &e);
        luaK_setoneret(fs, &e);
        luaK_storevar(fs, &cls, &e);
      }
    }
    else {  /* cada objeto tiene el suyo */
      int base = jcodelib(fs, LUAJ_BFIELD);
      luaK_exp2nextreg(fs, &cls);
      jstring2next(ls, name);
      if (!testnext(ls, '=')) {
        luaK_nil(fs, fs->freereg, 1);
        luaK_reserveregs(fs, 1);
      }
      else if (jisconst(ls))
        jexp2next(ls);
      else {  /* se calcula al crear cada objeto */
        jexpfunction(ls);
        init_exp(&e, VTRUE, 0);
        luaK_exp2nextreg(fs, &e);
      }
      jcodecall(fs, base, 0, line);
    }
  }
}


/*
** [local] class NOMBRE [extends exp] {miembro} end
*/
static void jclassstat (LexState *ls, int line, int islocal) {
  FuncState *fs = ls->fs;
  BlockCnt bl;
  lu_byte oldclass = ls->jclass;
  int base = fs->freereg;
  int vidx = fs->nactvar;  /* variable (oculta) con la clase */
  TString *name;
  expdesc e;
  luaX_next(ls);  /* salta 'class' */
  name = str_checkname(ls);
  /* clase, super = class(nombre, padre) */
  jcodelib(fs, LUAJ_BCLASS);
  jstring2next(ls, name);
  if (jisword(ls, "extends")) {
    luaX_next(ls);
    suffixedexp(ls, &e);
  }
  else
    init_exp(&e, VFALSE, 0);  /* nil es que el padre no existe */
  luaK_exp2nextreg(fs, &e);
  jcodecall(fs, base, 2, line);
  fs->freereg = cast_byte(base);
  if (!islocal) enterblock(fs, &bl, 0);
  if (islocal) new_localvar(ls, name);
  else new_localvarliteral(ls, "(class)");
  adjustlocalvars(ls, 1);
  luaK_reserveregs(fs, 1);
  if (islocal) enterblock(fs, &bl, 0);
  new_localvarliteral(ls, "super");
  adjustlocalvars(ls, 1);
  luaK_reserveregs(fs, 1);
  ls->jclass = 1;
  while (ls->t.token != TK_END && ls->t.token != TK_EOS) {
    if (!testnext(ls, ';') && !testnext(ls, ',')) {
      jmember(ls, vidx);
      fs->freereg = luaY_nvarstack(fs);
    }
  }
  ls->jclass = oldclass;
  jcheckend(ls, "class", line);
  if (!islocal) {
    expdesc cls;
    buildvar(ls, name, &e);
    check_readonly(ls, &e);
    init_var(fs, &cls, vidx);
    luaK_storevar(fs, &e, &cls);
    luaK_fixline(fs, line);
  }
  leaveblock(fs);
}

/* }====================================================================== */


/*
** Instrucciones que empiezan con una palabra que no es reservada. Devuelve
** 0 si el token actual no es ninguna de ellas.
*/
static int jstatement (LexState *ls, int line) {
  switch (*getstr(ls->t.seminfo.ts)) {
    case 'c': {
      if (jisstat(ls, "continue", 0)) {
        luaX_next(ls);
        jleave(ls, JCONTINUE, line);
        return 1;
      }
      if (jexpanded(ls) && jisprefix(ls, "class")) {
        jclassstat(ls, line, 0);
        return 1;
      }
      return 0;
    }
    case 'i': {
      if (!jisprefix(ls, "import")) return 0;
      jimportstat(ls, line);
      return 1;
    }
    case 's': {
      if (!jexpanded(ls) || !jisstat(ls, "switch", 1)) return 0;
      jswitchstat(ls, line);
      return 1;
    }
    case 't': {
      if (!jexpanded(ls) || !jisstat(ls, "try", 1)) return 0;
      jtrystat(ls, line);
      return 1;
    }
    case 'v': {  /* var x = 1: es local x = 1 */
      if (!jexpanded(ls) || !jisprefix(ls, "var")) return 0;
      luaX_next(ls);
      localstat(ls);
      return 1;
    }
    default: return 0;
  }
}

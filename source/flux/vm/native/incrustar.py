#!/usr/bin/env python3
"""Pasa los preludios (.js, .py) a cabeceras de C (un texto adentro del programa).

  python3 -I incrustar.py        (se corre después de cambiar un preludio)
"""
import os
here = os.path.dirname(os.path.abspath(__file__))
for name in ('fluxvm_js_prelude.js', 'fluxvm_py_prelude.py'):
    path = os.path.join(here, name)
    if not os.path.exists(path): continue
    out = ['/* hecho por incrustar.py con %s: no se edita a mano */' % name]
    for line in open(path, encoding='utf-8').read().split('\n'):
        out.append('"' + line.replace('\\', '\\\\').replace('"', '\\"').replace('\t', '\\t') + '\\n"')
    open(os.path.splitext(path)[0] + '.h', 'w', encoding='utf-8', newline='\n').write('\n'.join(out) + '\n')

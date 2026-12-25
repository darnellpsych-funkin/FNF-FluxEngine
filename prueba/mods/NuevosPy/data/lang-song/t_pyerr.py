def g(a, b):
    return a


def r():
    return r() + 1


pruebas = [
    lambda: [1, 2][5],
    lambda: boyfriend.noTiene,
    lambda: boyfriend.noTiene(),
    lambda: strumLineNotes.members.nada,
    lambda: strumLineNotes.members[500],
    lambda: FlxG.noHayEsto,
    lambda: None.x,
    lambda: None(),
    lambda: 5(),
    lambda: 1 + 'a',
    lambda: boyfriend + 1,
    lambda: g(1),
    lambda: g(1, 2, 3),
    lambda: g(1, 2, c=4),
    lambda: 1 / 0,
    lambda: {'a': 1}['b'],
    lambda: int('hola'),
    lambda: r(),
    lambda: exec('a = = 3'),
    lambda: exec('def f(:\n  pass'),
    lambda: exec('if True\n  pass'),
    lambda: exec('x = "abc'),
    lambda: exec('return 5'),
    lambda: exec('x = 1 2'),
    lambda: exec('try:\n  a = 1\nfinally:\n  a = 2'),
    lambda: __import__('nadaDeNada'),
    lambda: [x for x in 5],
    lambda: len(boyfriend),
    lambda: 'x' in boyfriend,
    lambda: 3 in 5,
    lambda: boyfriend[1],
    lambda: FlxSprite.noEsta(),
    lambda: ''.join(5),
    lambda: random(),
    lambda: getProperti('x'),
]


def onCreatePost():
    i = 0
    for prueba in pruebas:
        i += 1
        after(0.01 * i, prueba)

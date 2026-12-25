# sin import: un script normal
veces = 0


def onUpdate(elapsed):
    global veces
    veces += 1
    if veces == 5:
        setVar('py2_veces', veces)
    nulo = None
    if veces > 20 and veces < 40:
        nulo.z = 3


def onTweenCompleted(tag):
    setVar('py2_tweenCompleted', tag)


def onTimerCompleted(tag, loops, left):
    setVar('py2_timerCompleted', tag + str(loops) + str(left))


def onCreatePost():
    makeLuaSprite('pyCuadro', 'cuadro', 700, 100)
    setObjectCamera('pyCuadro', 'hud')
    addLuaSprite('pyCuadro', True)
    doTweenAngle('pyGiro', 'pyCuadro', 90, 0.5, 'linear')
    runTimer('pyReloj', 0.3, 2)
    pyCuadro.alpha = 0.5
    setVar('py2_cuadro', f"{getProperty('pyCuadro.alpha')} {pyCuadro.width}")
    setVar('py2_notas', f'{len([n for n in strumLineNotes])} {len(strumLineNotes.members)}')
    setVar('py2_claves', f"{hasattr(pyCuadro, 'alpha')} {hasattr(pyCuadro, 'nada')}")
    pyCuadro.miDato = [1, 2]
    pyCuadro.miDato.append(3)
    setVar('py2_dato', len(pyCuadro.miDato))
    try:
        pyCuadro.noTiene()
    except AttributeError as e:
        setVar('py2_error', 'AttributeError')
    vida()


def vida():
    try:
        health = health + 1
    except UnboundLocalError as e:
        setVar('py2_global', str(e))
    makeSprit(1)

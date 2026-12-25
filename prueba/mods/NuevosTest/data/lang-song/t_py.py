# prueba de Python en una canción
from flixel import FlxSprite, FlxG
from flixel.tweens import FlxTween, FlxEase
from flixel.util import FlxColor
import random
from lib.nave import Nave, sumar_nave
import lib.util as util


class Estrella(FlxSprite):
    creadas = 0

    def __init__(self, x, y, velocidad=100):
        super().__init__(x, y)
        self.velocidad = velocidad
        self.poder = {'tipo': 'fuego', 'cuanto': 3}
        self._vueltas = 0
        Estrella.creadas += 1
        self.makeGraphic(24, 24, FlxColor.YELLOW)

    @property
    def vueltas(self):
        return self._vueltas

    def update(self, elapsed):
        super().update(elapsed)
        self.y += self.velocidad * elapsed
        self.angle += self.poder['cuanto'] * 60 * elapsed
        self._vueltas += 1

    def describir(self):
        return f"Estrella {self.velocidad} {self.poder['tipo']}"


class Doble(Estrella):
    extra = 5

    def __init__(self, x):
        super().__init__(x, 40, 50)

    def describir(self):
        return super().describir() + f' doble {self.extra}'


pasos = []
eventos = []
estrella = None
doble = None
nave = None


def onCreate():
    setVar('py_create', True)
    setVar('py_texto', f'Hola {boyfriend.curCharacter}'.upper())
    setVar('py_song', f'{songName} {downscroll} {screenWidth} {curBpm}')
    setVar('py_lista', ','.join([str(i * i) for i in range(5) if i % 2 == 0]))
    setVar('py_mapa', sum({'a': 1, 'b': 2}.values()))
    a, *resto = [1, 2, 3]
    setVar('py_resto', resto)
    try:
        raise ValueError('uy')
    except ValueError as e:
        setVar('py_try', f'atajado {e}')
    setVar('py_this', f'{game is PlayState.instance} {bf is boyfriend} {FlxG.width}')
    setVar('py_random', 1 <= random.randint(1, 3) <= 3)


def onCreatePost():
    global estrella, doble, nave
    estrella = Estrella(300, 20)
    add(estrella)
    setVar('py_creada', f'{isinstance(estrella, Estrella)} {isinstance(estrella, FlxSprite)}')
    estrella.cameras = [camHUD]
    doble = Doble(380)
    doble.cameras = [camHUD]
    doble.color = 0xFF00FFFF
    add(doble)
    setVar('py_describir', f'{estrella.describir()} | {doble.describir()} | {Estrella.creadas}')
    nave = Nave(600, 200)
    nave.cameras = [camHUD]
    add(nave)
    nave.volar(50)
    setVar('py_nave', f'{int(nave.y)} {sumar_nave(2)} {util.doble(4)}')

    makeLuaText('pyTexto', 'Python', 400, 20, 230)
    addLuaText('pyTexto')
    setVar('py_luatext', pyTexto.text)

    FlxTween.tween(estrella, {'x': 500}, 1, ease=FlxEase.quadOut, onComplete=lambda t: setVar('py_tween', round(estrella.x)))
    FlxTimer().start(0.5, lambda t: setVar('py_timer', True))
    FlxTimer().start(0.2, lambda t: noExisteEsto())
    after(0.3, lambda: eventos.append('after'))
    reloj = every(0.2, tictac)
    eventos.append('e')
    estrella.reloj = reloj
    game.health = 1.4
    curar()
    setVar('py_health', health)
    grupo = FlxSpriteGroup(5, 5)
    grupo.add(FlxSprite(1, 1))
    setVar('py_grupo', f'{len(grupo.members)} {int(grupo.members[0].x)} {len([s for s in grupo])}')
    start(secuencia())


def curar():
    global health
    health += 0.1


def tictac():
    eventos.append('i')
    if eventos.count('i') == 3:
        estrella.reloj.cancel()


def secuencia():
    yield 0.4
    eventos.append('wait')
    yield waitBeat(2)
    eventos.append('beat')
    yield wait(0.1)
    yield waitStep(3)
    setVar('py_yield', ','.join(eventos))
    raise RuntimeError('desde una corrutina')


@on('beatHit')
def al_beat(beat):
    if beat == 4:
        setVar('py_on', f'beat {beat}')


def onBeatHit(beat):
    pasos.append(beat)


def goodNoteHit(nota):
    setVar('py_nota', f'{nota.noteData} {isinstance(nota, Note)}')


def onSongStart():
    setVar('py_songstart', True)
    yield 0.5
    setVar('py_songstart2', 'medio segundo')


def leer():
    return [len(pasos) > 3, estrella.y > 40, estrella.vueltas > 10, estrella.angle > 10, nave.x > 610, len(unspawnNotes) > 0]

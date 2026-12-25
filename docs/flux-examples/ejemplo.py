# Ejemplo de Python (.py).
# Ponlo en mods/TuMod/scripts/ (todas las canciones) o en mods/TuMod/data/<canción>/
import random
from flixel import FlxSprite
from flixel.tweens import FlxTween, FlxEase
from lib.utiles import colores  # scripts/lib/utiles.py


# una clase del script, que hereda de una del juego
class Luz(FlxSprite):
    def __init__(self, x):
        super().__init__(x, 0)
        self.makeGraphic(80, 720, random.choice(colores))
        self.alpha = 0
        self.fuerza = 0

    def update(self, elapsed):
        super().update(elapsed)
        self.fuerza = max(0, self.fuerza - elapsed * 2)
        self.alpha = self.fuerza * 0.5

    def prender(self, fuerza=1):
        self.fuerza = fuerza


luces = []


def onCreatePost():
    for i in range(6):
        luz = Luz(60 + i * 210)
        luz.cameras = [camHUD]
        insert(0, luz)
        luces.append(luz)


# una función con yield puede esperar sin detener el juego
def onSongStart():
    makeLuaText('cartel', '¡Luces!', 1280, 0, 300)
    setTextSize('cartel', 64)
    addLuaText('cartel')
    yield 1             # segundos
    yield waitBeat(4)   # también waitStep(2) y waitFor('evento')
    FlxTween.tween(cartel, {'alpha': 0}, 1, ease=FlxEase.quadOut)


# varias funciones para el mismo evento
@on('beatHit')
def prender_una(beat):
    luces[beat % len(luces)].prender()


@on('sectionHit')
def prender_todas(seccion):
    for luz in luces:
        luz.prender(0.6)


racha = 0


def goodNoteHit(nota):
    global racha
    racha += 1
    if racha == 50:
        game.health = 2
        print(f'¡Racha de {racha}!', {'nota': nota.noteData})


def noteMiss(nota):
    global racha
    racha = 0

from flixel import FlxSprite

contador = 0


def sumar_nave(n):
    global contador
    contador += n
    return contador


class Nave(FlxSprite):
    def __init__(self, x, y):
        super().__init__(x, y)
        self.makeGraphic(40, 20, FlxColor.RED)

    def volar(self, cuanto):
        self.y -= cuanto

    def update(self, elapsed):
        super().update(elapsed)
        self.x += 20 * elapsed

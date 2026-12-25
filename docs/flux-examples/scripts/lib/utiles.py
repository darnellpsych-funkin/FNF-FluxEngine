# Cosas para otros .py: from lib.utiles import colores
colores = [0xFFFF4466, 0xFF44AAFF, 0xFFFFDD33, 0xFF66EE88]


def limitar(n, desde, hasta):
    return min(hasta, max(desde, n))

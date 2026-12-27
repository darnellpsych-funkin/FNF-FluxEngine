// ejemplo.bf: un poco de todo.
var racha = 0
var cartel // se llena cuando empieza

cuando empieza
	decir "Hola {bf.curCharacter}, hoy toca {cancion}"
	cartel = texto("Racha: 0", 20, 200, 28, "amarillo")
listo

cada 4 golpes
	rebote 0.03
listo

cuando nota (n)
	racha += 1
	cartel.text = "Racha: {racha}"
	pregunta racha % 50 es 0
		saltar
		curar 0.2
		decir "¡{racha} seguidas!" "dorado"
	listo
	pregunta n.noteType es "Hey!" entonces animar bf "hey"
listo

cuando fallar
	racha = 0
	cartel.text = "Racha: 0"
	sacudir 0.005 0.1
listo

cuando mitad
	destello "blanco" 0.5
	girar camara 3 0.5 "quadOut"
	esperar 1 segundo
	girar camara 0 0.5 "quadIn"
listo

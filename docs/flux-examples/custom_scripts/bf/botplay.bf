// botplay.bf: con la tecla B se prende y se apaga el botplay en cualquier canción.
// Es un script "desde cero" (ver lenguaje.json). Va en custom_scripts/bf/ al lado de la carpeta mods.

cuando empieza
	botplay = leer("prendido", botplay) // si nunca se usó, queda como está en las opciones
	avisar
fin

cuando tecla "B"
	botplay = no botplay
	guardar "prendido" botplay // la próxima canción empieza igual
	avisar
fin

funcion avisar
	si botplay
		decir "Botplay prendido (tecla B)" "verde"
	sino
		decir "Botplay apagado (tecla B)" "rojo"
	fin
fin

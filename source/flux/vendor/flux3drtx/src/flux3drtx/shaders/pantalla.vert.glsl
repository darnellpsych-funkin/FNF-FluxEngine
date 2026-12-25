// Un triangulo que tapa toda la imagen
out vec2 vPantalla;
uniform float uVoltear; // las imagenes de Flixel empiezan arriba, y las de OpenGL abajo

void main()
{
	vec2 lugar = vec2(float((gl_VertexID & 1) << 2), float((gl_VertexID & 2) << 1));
	vPantalla = lugar * 0.5;
	if (uVoltear > 0.5) vPantalla.y = 1.0 - vPantalla.y;
	gl_Position = vec4(lugar - 1.0, 0.0, 1.0);
}

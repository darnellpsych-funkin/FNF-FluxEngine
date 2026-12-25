// El resplandor de lo que brilla mucho: la imagen se achica varias veces...
in vec2 vPantalla;
uniform sampler2D tColor;
uniform vec4 uDatos; // desde cuanta luz brilla, y si es la primera vez
salida 0 oColor;

vec3 leer(vec2 d)
{
	vec3 c = min(textureLod(tColor, vPantalla + d / vec2(textureSize(tColor, 0)), 0.0).rgb, vec3(24.0));
	if (uDatos.y > 0.5)
	{
		float luz = max(c.r, max(c.g, c.b));
		c *= max(luz - uDatos.x, 0.0) / max(luz, 1e-4);
	}
	return c;
}

void main()
{
	vec3 suma = leer(vec2(0.0)) * 4.0;
	suma += leer(vec2(-1.0, -1.0)) + leer(vec2(1.0, -1.0)) + leer(vec2(-1.0, 1.0)) + leer(vec2(1.0, 1.0));
	oColor = vec4(suma / 8.0, 1.0);
}

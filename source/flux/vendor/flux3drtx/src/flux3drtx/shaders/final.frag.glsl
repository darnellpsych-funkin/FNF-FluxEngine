// De la luz calculada a los colores de la pantalla
#incluir comun
in vec2 vPantalla;
uniform sampler2D tEscena;
uniform sampler2D tBloom;
uniform vec4 uFinal0;  // exposicion, resplandor, saturacion, contraste
uniform vec4 uFinal1;  // oscuridad de los bordes, grano, cuadro, si se cuida el color
uniform vec4 uTinte;
salida 0 oColor;

// "PBR Neutral" de Khronos: los colores quedan como los eligio el artista, y solo se frenan los muy fuertes
vec3 neutral(vec3 c)
{
	float x = min(c.r, min(c.g, c.b));
	float corrido = x < 0.08 ? x - 6.25 * x * x : 0.04;
	c -= corrido;
	float pico = max(c.r, max(c.g, c.b));
	if (pico < 0.76) return c;
	float d = 0.24;
	float nuevo = 1.0 - d * d / (pico + d - 0.76);
	c *= nuevo / pico;
	return mix(c, vec3(nuevo), 1.0 - 1.0 / (0.15 * (pico - nuevo) + 1.0));
}

// Mas de pelicula (la cuenta de Narkowicz para ACES)
vec3 pelicula(vec3 c) { return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), 0.0, 1.0); }

vec3 revelar(vec3 color)
{
	color *= uFinal0.x * uTinte.rgb;
	vec2 c = vPantalla - 0.5;
	color *= mix(1.0, smoothstep(0.85, 0.25, dot(c, c) * 1.6), uFinal1.x);
	color = uFinal1.w > 0.5 ? neutral(color) : pelicula(color);
	color = aPantalla(color);
	color = mix(vec3(brillo(color)), color, uFinal0.z);
	return clamp((color - 0.5) * uFinal0.w + 0.5, 0.0, 1.0);
}

void main()
{
	vec4 escena = textureLod(tEscena, vPantalla, 0.0);
	vec3 resplandor = textureLod(tBloom, vPantalla, 0.0).rgb * uFinal0.y;
	float a = clamp(escena.a, 0.0, 1.0);
	vec3 color = revelar(escena.rgb / max(a, 0.004) + resplandor) * a;
	if (a < 0.999)
	{
		// (donde no hay nada, el resplandor y lo que solo suma luz se suman a lo que haya atras)
		color += revelar(resplandor) * (1.0 - a);
		color = mix(revelar(escena.rgb + resplandor), color, smoothstep(0.0, 0.04, a));
	}
	float r = ruido(gl_FragCoord.xy, uFinal1.z) - 0.5;
	color += r * (uFinal1.y + 1.0 / 255.0) * a;
	color = clamp(color, 0.0, 1.0);
	// (Flixel no dibuja lo que es del todo transparente, aunque tenga luz para sumar)
	if (a < 0.004 && max(color.r, max(color.g, color.b)) > 0.003) a = 0.0045;
	oColor = vec4(color, a);
}

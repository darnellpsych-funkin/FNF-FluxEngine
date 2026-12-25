// Lo que usan casi todos los shaders. Los colores se calculan en "lineal" (la luz de verdad) y al final se pasan a los de la pantalla.
const float PI = 3.14159265;

vec3 aLineal(vec3 color) { return pow(max(color, vec3(0.0)), vec3(2.2)); }
vec3 aPantalla(vec3 color) { return pow(max(color, vec3(0.0)), vec3(1.0 / 2.2)); }
float brillo(vec3 color) { return dot(color, vec3(0.2126, 0.7152, 0.0722)); }
float saturar(float x) { return clamp(x, 0.0, 1.0); }

// Un numero al azar por pixel, que cambia en cada cuadro
float ruido(vec2 pixel, float cuadro)
{
	pixel += mod(cuadro, 64.0) * 5.588238;
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

// El cielo: tres colores (arriba, horizonte y abajo) o una imagen panoramica
uniform sampler2D tCielo;
uniform vec4 uCielo[3];
uniform vec4 uCieloDatos; // si hay imagen, cuanto gira, cuanta luz, y el mipmap mas chico

vec3 cielo(vec3 hacia, float borroso)
{
	if (uCieloDatos.x > 0.5)
	{
		vec2 lugar = vec2(atan(hacia.z, hacia.x) / (2.0 * PI) + 0.5 + uCieloDatos.y, acos(clamp(hacia.y, -1.0, 1.0)) / PI);
		vec3 color = textureLod(tCielo, lugar, borroso * uCieloDatos.w).rgb;
		return (uCieloDatos.x > 1.5 ? color : aLineal(color)) * uCieloDatos.z;
	}
	float alto = hacia.y;
	float suave = mix(0.02, 0.6, borroso);
	vec3 color = mix(uCielo[1].rgb, uCielo[0].rgb, pow(saturar(alto), mix(0.6, 1.0, borroso)));
	return mix(uCielo[2].rgb, color, smoothstep(-suave, suave, alto)) * uCieloDatos.z;
}

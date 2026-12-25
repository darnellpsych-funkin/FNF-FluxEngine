#ifdef TRAZADO
// Lo que calcularon los rayos esta a la mitad de tamano: se mezclan los cuatro puntos mas cercanos que sean de la misma superficie.
uniform sampler2D tRayos0;
uniform sampler2D tRayos1;
uniform sampler2D tRayos2;
uniform sampler2D tGuia; // la normal y la distancia de cada punto calculado
uniform vec2 uCerca;     // para pasar de la profundidad a la distancia

float distancia(float fondo) { return uCerca.x / (uCerca.y - fondo); }

void leerTrazado(vec2 donde, vec3 normal, float fondo, out vec4 a, out vec4 b, out vec4 c)
{
	vec2 tam = vec2(textureSize(tGuia, 0));
	vec2 p = donde * tam - 0.5;
	ivec2 base = ivec2(floor(p));
	vec2 f = fract(p);
	float lejos = distancia(fondo);
	float total = 0.0;
	a = b = c = vec4(0.0);
	for (int i = 0; i < 4; i++)
	{
		ivec2 d = ivec2(i & 1, i >> 1);
		ivec2 q = clamp(base + d, ivec2(0), ivec2(tam) - 1);
		vec4 guia = texelFetch(tGuia, q, 0);
		float peso = (d.x == 1 ? f.x : 1.0 - f.x) * (d.y == 1 ? f.y : 1.0 - f.y) + 0.001;
		peso *= pow(max(dot(guia.xyz, normal), 0.0), 16.0) + 1e-4;
		peso *= exp(-abs(guia.w - lejos) / (lejos * 0.02 + 0.01)) + 1e-5;
		a += texelFetch(tRayos0, q, 0) * peso;
		b += texelFetch(tRayos1, q, 0) * peso;
		c += texelFetch(tRayos2, q, 0) * peso;
		total += peso;
	}
	a /= total;
	b /= total;
	c /= total;
}
#endif

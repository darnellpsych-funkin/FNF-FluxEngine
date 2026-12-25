// Por cada punto de la imagen: un rayo de luz que rebota, uno de reflejo, y los de las sombras.
#incluir comun
#incluir luces
#incluir rayos
in vec2 vPantalla;
uniform sampler2D tG0;
uniform sampler2D tG1;
uniform sampler2D tG2;
uniform sampler2D tFondo;
uniform mat4 uAlMundo;
uniform vec3 uOjo;
uniform vec4 uAmbiente;
uniform float uCuadro;
uniform vec2 uCerca;
uniform vec4 uOpciones; // hasta que aspereza se trazan los reflejos, cuan lejos llegan los rayos, si hay rebotes, y si hay reflejos
salida 0 oRebote;
salida 1 oReflejo;
salida 2 oSombras;
salida 3 oGuia;

uvec3 mezclar(uvec3 v)
{
	v = v * 1664525u + 1013904223u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	return v;
}

// Dos numeros al azar por pixel, que cuadro a cuadro se reparten parejo
vec2 azar(uint cual)
{
	uvec3 h = mezclar(uvec3(uvec2(gl_FragCoord.xy), cual));
	return fract(vec2(h.xy) * (1.0 / 4294967296.0) + uCuadro * vec2(0.7548776662, 0.5698402910));
}

mat3 ejes(vec3 n)
{
	float s = n.z >= 0.0 ? 1.0 : -1.0;
	float a = -1.0 / (s + n.z);
	float b = n.x * n.y * a;
	return mat3(vec3(1.0 + s * n.x * n.x * a, s * b, -s * n.x), vec3(b, s + n.y * n.y * a, -n.y), n);
}

float sombra(vec3 lugar, vec3 hacia, float hasta) { return trazar(lugar, hacia, hasta, true).triangulo == -1 ? 1.0 : 0.0; }

vec3 haciaElSol(vec2 r)
{
	float a = r.x * 2.0 * PI;
	return normalize(uSolHacia.xyz + ejes(uSolHacia.xyz) * vec3(vec2(cos(a), sin(a)) * sqrt(r.y) * uSolHacia.w, 0.0));
}

// La luz que viene de donde pego un rayo
vec3 luzDe(vec3 desde, vec3 hacia, Golpe g, uint cual)
{
	if (g.triangulo == -1) return cielo(hacia, 0.0);
	Punto p = mirar(g, hacia);
	if (p.sinLuz) return p.color + p.luz;
	vec3 lugar = desde + hacia * g.t + p.normal * 0.004;
	vec3 suma = p.luz;
	vec3 mate = p.color * (1.0 - p.metal * 0.7);
	float nl = dot(p.normal, uSolHacia.xyz);
	if (nl > 0.0 && uSolColor.r + uSolColor.g + uSolColor.b > 0.0) suma += mate * uSolColor.rgb * nl * (uSolColor.a > 0.5 ? sombra(lugar, haciaElSol(azar(cual)), 1000.0) : 1.0);
	for (int i = 0; i < uCuantas; i++)
	{
		vec3 l;
		float lejos;
		vec3 fuerza = lampara(i, lugar, l, lejos);
		suma += mate * fuerza * saturar(dot(p.normal, l));
	}
	return suma + mate * (cielo(p.normal, 1.0) * 0.5 + uAmbiente.rgb);
}

vec3 frenar(vec3 color) { return color * min(1.0, 12.0 / max(brillo(color), 1e-4)); }

void main()
{
	ivec2 tam = textureSize(tFondo, 0);
	ivec2 aca = min(ivec2(vPantalla * vec2(tam)), tam - 1);
	float fondo = texelFetch(tFondo, aca, 0).r;
	oRebote = oReflejo = vec4(0.0);
	oSombras = vec4(1.0);
	oGuia = vec4(0.0, 0.0, 0.0, 1e6);
	if (fondo >= 1.0 || texelFetch(tG2, aca, 0).a > 0.5) return;
	vec2 pantalla = (vec2(aca) + 0.5) / vec2(tam);
	vec4 q = uAlMundo * vec4(vec3(pantalla, fondo) * 2.0 - 1.0, 1.0);
	vec3 lugar = q.xyz / q.w;
	vec4 g1 = texelFetch(tG1, aca, 0);
	vec3 normal = normalize(g1.xyz);
	float lejos = uCerca.x / (uCerca.y - fondo);
	vec3 mirada = normalize(lugar - uOjo);
	oGuia = vec4(normal, lejos);
	vec3 desde = lugar + normal * (0.003 + lejos * 0.0008);

	// la luz que rebota
	if (uOpciones.z > 0.5)
	{
		vec2 r = azar(0u);
		float a = r.x * 2.0 * PI;
		vec3 hacia = normalize(ejes(normal) * vec3(vec2(cos(a), sin(a)) * sqrt(r.y), sqrt(max(0.0, 1.0 - r.y))));
		Golpe g = trazar(desde, hacia, uOpciones.y, false);
		oRebote = vec4(frenar(luzDe(desde, hacia, g, 1u)), g.triangulo == -1 ? 1.0 : saturar(g.t / 2.5));
	}
	else
		oRebote = vec4(cielo(normal, 1.0), 1.0);

	// el reflejo
	float aspereza = g1.a;
	if (uOpciones.w > 0.5 && aspereza < uOpciones.x)
	{
		vec2 r = azar(2u);
		float a = aspereza * aspereza;
		float giro = r.x * 2.0 * PI;
		float c = sqrt((1.0 - r.y * 0.85) / (1.0 + (a * a - 1.0) * r.y * 0.85));
		float s = sqrt(max(0.0, 1.0 - c * c));
		vec3 medio = normalize(ejes(normal) * vec3(cos(giro) * s, sin(giro) * s, c));
		vec3 hacia = reflect(mirada, medio);
		if (dot(hacia, normal) < 0.0) hacia = reflect(mirada, normal);
		Golpe g = trazar(desde, hacia, uOpciones.y, false);
		oReflejo = vec4(frenar(luzDe(desde, hacia, g, 3u)), min(g.t, 100.0));
	}

	// las sombras del sol y de tres lamparas
	if (uSolColor.a > 0.5) oSombras.r = dot(normal, uSolHacia.xyz) > 0.0 ? sombra(desde, haciaElSol(azar(4u)), 1000.0) : 0.0;
	for (int i = 0; i < uCuantas; i++)
	{
		vec4 datos = uLamparas[i * 4 + 3];
		if (datos.z < 0.5) continue;
		vec2 r = azar(5u + uint(i));
		float z = r.y * 2.0 - 1.0;
		float a = r.x * 2.0 * PI;
		vec3 punto = uLamparas[i * 4].xyz + vec3(vec2(cos(a), sin(a)) * sqrt(max(0.0, 1.0 - z * z)), z) * datos.y;
		vec3 d = punto - desde;
		float largo = length(d);
		float ve = largo > uLamparas[i * 4 + 1].w || dot(d, normal) <= 0.0 ? 0.0 : sombra(desde, d / largo, largo - 0.02);
		if (datos.z < 1.5) oSombras.g = ve;
		else if (datos.z < 2.5) oSombras.b = ve;
		else oSombras.a = ve;
	}
}

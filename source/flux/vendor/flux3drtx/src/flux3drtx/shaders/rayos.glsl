// Los rayos: recorren los triangulos de la escena, que estan guardados en texturas. Asi no hace falta una placa RTX.
uniform highp sampler2D tNodos;       // cajas: (minimo, a cual saltar si no le pega) y (maximo, -1 o los triangulos que tiene)
uniform highp sampler2D tTriangulos;  // tres por triangulo: (esquina, numero de vertice)
uniform highp sampler2D tVertices;    // dos por vertice: (normal, color) y (lugar en la imagen)
uniform highp sampler2D tObjetos;     // cuatro por objeto: tres filas para pasar del mundo al objeto, y (primera caja, ultima, si tiene huecos, material)
uniform highp sampler2D tMateriales;  // cuatro por material: (color, imagen), (luz, aspereza), (metal, sin luz, desde que transparencia), (repeticiones y corrimiento)
uniform sampler2DArray tImagenes;
uniform int uRaiz;
uniform int uFinal;

// Los personajes: cuadrados con una imagen
uniform int uDibujos;
uniform vec4 uDibujo[16];             // cuatro por cada uno: esquina y si no le importa la luz; eje x y si viene multiplicado; eje y; parte de la imagen
uniform sampler2D tDibujo0;
uniform sampler2D tDibujo1;
uniform sampler2D tDibujo2;
uniform sampler2D tDibujo3;

struct Golpe
{
	float t;        // a que distancia
	int triangulo;  // -1: nada; -2 y para abajo: un personaje
	vec2 donde;     // el lugar adentro del triangulo (o de la imagen)
	int objeto;
	bool atras;
};

ivec2 de(int i) { return ivec2(i & 2047, i >> 11); }

vec4 dibujo(int i, vec2 uv)
{
	vec4 parte = uDibujo[i * 4 + 3];
	uv = parte.xy + uv * parte.zw;
	if (i == 0) return textureLod(tDibujo0, uv, 0.0);
	if (i == 1) return textureLod(tDibujo1, uv, 0.0);
	if (i == 2) return textureLod(tDibujo2, uv, 0.0);
	return textureLod(tDibujo3, uv, 0.0);
}

bool caja(vec3 a, vec3 b, vec3 o, vec3 inversa, float t)
{
	vec3 x = (a - o) * inversa;
	vec3 y = (b - o) * inversa;
	vec3 entra = min(x, y);
	vec3 sale = max(x, y);
	return max(max(entra.x, entra.y), max(entra.z, 0.0)) <= min(min(sale.x, sale.y), min(sale.z, t));
}

vec3 invertir(vec3 d) { return 1.0 / (abs(d) + vec3(1e-9)) * vec3(d.x < 0.0 ? -1.0 : 1.0, d.y < 0.0 ? -1.0 : 1.0, d.z < 0.0 ? -1.0 : 1.0); }

bool hueco(int triangulo, vec2 donde, int material)
{
	vec4 datos = texelFetch(tMateriales, de(material * 4 + 2), 0);
	float capa = texelFetch(tMateriales, de(material * 4), 0).w;
	if (datos.z <= 0.0 || capa < 0.0) return false;
	int v0 = int(texelFetch(tTriangulos, de(triangulo * 3), 0).w);
	int v1 = int(texelFetch(tTriangulos, de(triangulo * 3 + 1), 0).w);
	int v2 = int(texelFetch(tTriangulos, de(triangulo * 3 + 2), 0).w);
	vec2 a = texelFetch(tVertices, de(v0 * 2 + 1), 0).xy;
	vec2 b = texelFetch(tVertices, de(v1 * 2 + 1), 0).xy;
	vec2 c = texelFetch(tVertices, de(v2 * 2 + 1), 0).xy;
	vec4 veces = texelFetch(tMateriales, de(material * 4 + 3), 0);
	vec2 uv = (a * (1.0 - donde.x - donde.y) + b * donde.x + c * donde.y) * veces.xy + veces.zw;
	return textureLod(tImagenes, vec3(uv, capa), 0.0).a < datos.z;
}

// Un objeto. Si `algo`, alcanza con que le pegue a cualquier cosa (para las sombras).
void recorrer(int nodo, int fin, vec3 o, vec3 d, int objeto, int huecos, bool algo, inout Golpe g)
{
	vec3 inversa = invertir(d);
	while (nodo < fin)
	{
		vec4 a = texelFetch(tNodos, de(nodo * 2), 0);
		vec4 b = texelFetch(tNodos, de(nodo * 2 + 1), 0);
		if (!caja(a.xyz, b.xyz, o, inversa, g.t))
		{
			nodo = int(a.w);
			continue;
		}
		if (b.w < 0.0)
		{
			nodo++;
			continue;
		}
		int hoja = int(b.w);
		int primero = hoja >> 3;
		int cuantos = hoja & 7;
		for (int i = 0; i < cuantos; i++)
		{
			int t = primero + i;
			vec3 v0 = texelFetch(tTriangulos, de(t * 3), 0).xyz;
			vec3 e1 = texelFetch(tTriangulos, de(t * 3 + 1), 0).xyz - v0;
			vec3 e2 = texelFetch(tTriangulos, de(t * 3 + 2), 0).xyz - v0;
			vec3 p = cross(d, e2);
			float det = dot(e1, p);
			if (abs(det) < 1e-12) continue;
			float id = 1.0 / det;
			vec3 s = o - v0;
			float u = dot(s, p) * id;
			if (u < 0.0 || u > 1.0) continue;
			vec3 q = cross(s, e1);
			float v = dot(d, q) * id;
			if (v < 0.0 || u + v > 1.0) continue;
			float lejos = dot(e2, q) * id;
			if (lejos <= 1e-4 || lejos >= g.t) continue;
			if (huecos >= 0 && hueco(t, vec2(u, v), huecos)) continue;
			g = Golpe(lejos, t, vec2(u, v), objeto, det < 0.0);
			if (algo) return;
		}
		nodo = int(a.w);
	}
}

Golpe trazar(vec3 o, vec3 d, float maximo, bool algo)
{
	Golpe g = Golpe(maximo, -1, vec2(0.0), -1, false);
	for (int i = 0; i < uDibujos; i++)
	{
		vec3 x = uDibujo[i * 4 + 1].xyz;
		vec3 y = uDibujo[i * 4 + 2].xyz;
		vec3 n = cross(x, y);
		float k = dot(d, n);
		if (abs(k) < 1e-6) continue;
		float t = dot(uDibujo[i * 4].xyz - o, n) / k;
		if (t < 1e-3 || t >= g.t) continue;
		vec3 q = o + d * t - uDibujo[i * 4].xyz;
		vec2 uv = vec2(dot(q, x) / dot(x, x), dot(q, y) / dot(y, y));
		if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0 || dibujo(i, uv).a < 0.5) continue;
		g = Golpe(t, -2 - i, uv, -1, false);
		if (algo) return g;
	}
	vec3 inversa = invertir(d);
	int nodo = uRaiz;
	while (nodo < uFinal)
	{
		vec4 a = texelFetch(tNodos, de(nodo * 2), 0);
		vec4 b = texelFetch(tNodos, de(nodo * 2 + 1), 0);
		if (!caja(a.xyz, b.xyz, o, inversa, g.t))
		{
			nodo = int(a.w);
			continue;
		}
		if (b.w < 0.0)
		{
			nodo++;
			continue;
		}
		int objeto = int(b.w) >> 3;
		vec4 f0 = texelFetch(tObjetos, de(objeto * 4), 0);
		vec4 f1 = texelFetch(tObjetos, de(objeto * 4 + 1), 0);
		vec4 f2 = texelFetch(tObjetos, de(objeto * 4 + 2), 0);
		vec4 datos = texelFetch(tObjetos, de(objeto * 4 + 3), 0);
		vec4 desde = vec4(o, 1.0);
		vec3 o2 = vec3(dot(f0, desde), dot(f1, desde), dot(f2, desde));
		vec3 d2 = vec3(dot(f0.xyz, d), dot(f1.xyz, d), dot(f2.xyz, d)); // (sin normalizar: asi la distancia es la del mundo)
		recorrer(int(datos.x), int(datos.y), o2, d2, objeto, datos.z > 0.5 ? int(datos.w) : -1, algo, g);
		if (algo && g.triangulo != -1) return g;
		nodo = int(a.w);
	}
	return g;
}

struct Punto
{
	vec3 normal;
	vec3 color;
	vec3 luz;
	float metal;
	float aspereza;
	bool sinLuz;
};

// El color de un vertice, guardado en los bits de un numero
vec3 pintura(float datos)
{
	uint b = floatBitsToUint(datos);
	return aLineal(vec3(float(b & 255u), float((b >> 8u) & 255u), float((b >> 16u) & 255u)) / 255.0);
}

Punto mirar(Golpe g, vec3 d)
{
	Punto p;
	if (g.triangulo < -1)
	{
		int i = -2 - g.triangulo;
		p.normal = normalize(cross(uDibujo[i * 4 + 1].xyz, uDibujo[i * 4 + 2].xyz));
		if (dot(p.normal, d) > 0.0) p.normal = -p.normal;
		vec4 c = dibujo(i, g.donde);
		p.color = aLineal(uDibujo[i * 4 + 1].w > 0.5 ? c.rgb / max(c.a, 0.01) : c.rgb);
		p.luz = vec3(0.0);
		p.metal = 0.0;
		p.aspereza = 0.9;
		p.sinLuz = uDibujo[i * 4].w > 0.5;
		return p;
	}
	int v0 = int(texelFetch(tTriangulos, de(g.triangulo * 3), 0).w);
	int v1 = int(texelFetch(tTriangulos, de(g.triangulo * 3 + 1), 0).w);
	int v2 = int(texelFetch(tTriangulos, de(g.triangulo * 3 + 2), 0).w);
	vec3 peso = vec3(1.0 - g.donde.x - g.donde.y, g.donde);
	vec4 a = texelFetch(tVertices, de(v0 * 2), 0);
	vec4 b = texelFetch(tVertices, de(v1 * 2), 0);
	vec4 c = texelFetch(tVertices, de(v2 * 2), 0);
	vec3 n = a.xyz * peso.x + b.xyz * peso.y + c.xyz * peso.z;
	vec3 f0 = texelFetch(tObjetos, de(g.objeto * 4), 0).xyz;
	vec3 f1 = texelFetch(tObjetos, de(g.objeto * 4 + 1), 0).xyz;
	vec3 f2 = texelFetch(tObjetos, de(g.objeto * 4 + 2), 0).xyz;
	p.normal = normalize(f0 * n.x + f1 * n.y + f2 * n.z);
	if (dot(p.normal, d) > 0.0) p.normal = -p.normal;
	vec4 a2 = texelFetch(tVertices, de(v0 * 2 + 1), 0);
	vec4 b2 = texelFetch(tVertices, de(v1 * 2 + 1), 0);
	vec4 c2 = texelFetch(tVertices, de(v2 * 2 + 1), 0);
	vec2 uv = a2.xy * peso.x + b2.xy * peso.y + c2.xy * peso.z;
	int material = int(texelFetch(tObjetos, de(g.objeto * 4 + 3), 0).w);
	vec4 m0 = texelFetch(tMateriales, de(material * 4), 0);
	vec4 m1 = texelFetch(tMateriales, de(material * 4 + 1), 0);
	vec4 m2 = texelFetch(tMateriales, de(material * 4 + 2), 0);
	vec4 m3 = texelFetch(tMateriales, de(material * 4 + 3), 0);
	uv = uv * m3.xy + m3.zw;
	p.color = m0.rgb * (pintura(a.w) * peso.x + pintura(b.w) * peso.y + pintura(c.w) * peso.z);
	if (m0.w >= 0.0) p.color *= aLineal(textureLod(tImagenes, vec3(uv, m0.w), 0.0).rgb);
	p.luz = m1.rgb;
	p.aspereza = m1.w;
	p.metal = m2.x;
	p.sinLuz = m2.y > 0.5;
	return p;
}

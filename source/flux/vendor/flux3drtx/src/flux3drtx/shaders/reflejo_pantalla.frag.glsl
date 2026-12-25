// Reflejos con lo que ya se ve en la imagen: no son rayos de verdad, y lo que esta afuera de la pantalla no sale.
#incluir comun
in vec2 vPantalla;
uniform sampler2D tEscena;
uniform sampler2D tG1;
uniform sampler2D tG2;
uniform sampler2D tFondo;
uniform mat4 uAlMundo;
uniform mat4 uCamara;
uniform vec3 uOjo;
uniform vec2 uCerca;
uniform float uCuadro;
uniform float uMips;
salida 0 oColor;

float distancia(float fondo) { return uCerca.x / (uCerca.y - fondo); }

void main()
{
	oColor = vec4(0.0);
	float fondo = texture(tFondo, vPantalla).r;
	vec4 g1 = texture(tG1, vPantalla);
	if (fondo >= 1.0 || g1.a > 0.65 || texture(tG2, vPantalla).a > 0.5) return;
	vec4 p = uAlMundo * vec4(vec3(vPantalla, fondo) * 2.0 - 1.0, 1.0);
	vec3 lugar = p.xyz / p.w;
	vec3 normal = normalize(g1.xyz);
	vec3 hacia = reflect(normalize(lugar - uOjo), normal);
	vec4 a = uCamara * vec4(lugar + normal * 0.02, 1.0);
	vec4 b = uCamara * vec4(lugar + normal * 0.02 + hacia * 30.0, 1.0);
	if (b.w < 0.1) b = mix(a, b, (a.w - 0.1) / (a.w - b.w));
	vec3 desde = a.xyz / a.w * 0.5 + 0.5;
	vec3 hasta = b.xyz / b.w * 0.5 + 0.5;
	vec3 d = hasta - desde;
	// hasta donde se sale de la imagen
	float t = 1.0;
	for (int i = 0; i < 2; i++) if (abs(d[i]) > 1e-5) t = min(t, max((d[i] > 0.0 ? 1.0 - desde[i] : -desde[i]) / d[i], 0.0));
	const int PASOS = 40;
	float r = ruido(gl_FragCoord.xy, uCuadro);
	float antes = 0.0;
	for (int i = 0; i < PASOS; i++)
	{
		float k = (float(i) + r) / float(PASOS);
		k = t * k * (0.4 + 0.6 * k);
		vec3 s = desde + d * k;
		float rayo = distancia(s.z);
		float hay = distancia(textureLod(tFondo, s.xy, 0.0).r);
		if (rayo > hay && rayo - hay < 0.6 + rayo * 0.05)
		{
			float x = antes;
			float y = k;
			for (int j = 0; j < 5; j++)
			{
				float m = (x + y) * 0.5;
				vec3 q = desde + d * m;
				if (distancia(q.z) > distancia(textureLod(tFondo, q.xy, 0.0).r)) y = m;
				else x = m;
			}
			vec3 q = desde + d * y;
			if (textureLod(tFondo, q.xy, 0.0).r >= 1.0) return;
			vec2 borde = smoothstep(vec2(0.0), vec2(0.12), q.xy) * smoothstep(vec2(0.0), vec2(0.12), 1.0 - q.xy);
			float seguro = borde.x * borde.y * saturar(1.0 - (g1.a - 0.35) / 0.3) * saturar(1.2 - y);
			if (dot(texture(tG1, q.xy).xyz, hacia) > 0.2) return; // (es la parte de atras de algo)
			oColor = vec4(textureLod(tEscena, q.xy, g1.a * uMips * 0.8).rgb, seguro);
			return;
		}
		antes = k;
	}
}

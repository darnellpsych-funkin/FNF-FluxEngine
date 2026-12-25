// Los rincones, donde llega menos luz
#incluir comun
in vec2 vPantalla;
uniform sampler2D tG1;
uniform sampler2D tFondo;
uniform mat4 uAlMundo;
uniform mat4 uCamara;
uniform vec2 uCerca;
uniform float uCuadro;
uniform float uRadio;
salida 0 oColor;

float distancia(float fondo) { return uCerca.x / (uCerca.y - fondo); }

void main()
{
	oColor = vec4(1.0);
	float fondo = texture(tFondo, vPantalla).r;
	if (fondo >= 1.0) return;
	vec4 p = uAlMundo * vec4(vec3(vPantalla, fondo) * 2.0 - 1.0, 1.0);
	vec3 lugar = p.xyz / p.w;
	vec3 normal = normalize(texture(tG1, vPantalla).xyz);
	float giro = ruido(gl_FragCoord.xy, uCuadro) * 6.2831853;
	vec3 t = normalize(abs(normal.y) < 0.9 ? cross(normal, vec3(0.0, 1.0, 0.0)) : cross(normal, vec3(1.0, 0.0, 0.0)));
	vec3 s = cross(normal, t);
	float suma = 0.0;
	for (int i = 0; i < 10; i++)
	{
		float a = giro + float(i) * 2.399963;
		float h = (float(i) + 0.5) / 10.0;
		vec3 hacia = (t * cos(a) + s * sin(a)) * sqrt(1.0 - h * h) + normal * h;
		vec3 q = lugar + hacia * uRadio * mix(0.15, 1.0, fract(float(i) * 0.618034 + giro));
		vec4 c = uCamara * vec4(q, 1.0);
		vec3 k = c.xyz / c.w * 0.5 + 0.5;
		float hay = distancia(textureLod(tFondo, k.xy, 0.0).r);
		float d = c.w - hay;
		if (d > 0.02) suma += smoothstep(0.0, 1.0, uRadio / d);
	}
	oColor = vec4(1.0 - suma / 10.0 * 0.85);
}

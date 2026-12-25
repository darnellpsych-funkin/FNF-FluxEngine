// Suma los reflejos y la niebla
#incluir comun
#incluir material
#incluir trazado_leer
in vec2 vPantalla;
uniform sampler2D tEscena;
uniform sampler2D tG0;
uniform sampler2D tG1;
uniform sampler2D tG2;
uniform sampler2D tFondo;
uniform sampler2D tReflejo;
uniform sampler2D tEspejo;
uniform vec4 uEspejo;        // el plano que refleja como un espejo
uniform vec4 uEspejoDatos;   // si hay, cuanto se ondula, y el mipmap mas chico
uniform mat4 uAlMundo;
uniform vec3 uOjo;
uniform vec4 uNiebla;        // color, y si hay
uniform vec4 uNieblaDatos;   // donde empieza, donde termina, desde que altura, y cuanto baja con la altura
uniform vec4 uReflejos;      // si hay reflejos de pantalla, y hasta que aspereza se trazan
uniform float uOpaco;
salida 0 oColor;

void main()
{
	vec3 color = textureLod(tEscena, vPantalla, 0.0).rgb;
	float fondo = texture(tFondo, vPantalla).r;
	vec4 p = uAlMundo * vec4(vec3(vPantalla, fondo) * 2.0 - 1.0, 1.0);
	vec3 lugar = p.xyz / p.w;
	vec3 mirada = lugar - uOjo;
	float lejos = length(mirada);
	mirada /= lejos;
	if (fondo < 1.0 && texture(tG2, vPantalla).a < 0.5)
	{
		vec4 g0 = texture(tG0, vPantalla);
		vec4 g1 = texture(tG1, vPantalla);
		vec3 normal = normalize(g1.xyz);
		vec3 hacia = reflect(mirada, normal);
		vec3 f0 = mix(vec3(0.04), aLineal(g0.rgb), g0.a);
		vec3 cuanto = reflejoDelMaterial(f0, g1.a, saturar(dot(normal, -mirada)));
		vec3 reflejo = cielo(hacia, g1.a);
#ifdef TRAZADO
		vec4 rebote;
		vec4 rayo;
		vec4 sombras;
		leerTrazado(vPantalla, normal, fondo, rebote, rayo, sombras);
		reflejo = mix(rayo.rgb, rebote.rgb, smoothstep(uReflejos.y - 0.15, uReflejos.y, g1.a));
#else
		if (uEspejoDatos.x > 0.5 && dot(normal, uEspejo.xyz) > 0.8 && abs(dot(lugar, uEspejo.xyz) + uEspejo.w) < 0.06)
		{
			vec3 torcido = normal - uEspejo.xyz * dot(normal, uEspejo.xyz);
			vec2 donde = vPantalla + (torcido.xz + torcido.y) * uEspejoDatos.y;
			vec4 espejo = textureLod(tEspejo, clamp(donde, 0.0, 1.0), g1.a * uEspejoDatos.z * 1.4);
			reflejo = mix(reflejo, espejo.rgb / max(espejo.a, 0.001), smoothstep(0.0, 0.2, espejo.a));
		}
		else if (uReflejos.x > 0.5)
		{
			vec4 de = texture(tReflejo, vPantalla);
			reflejo = mix(reflejo, de.rgb, de.a);
		}
#endif
		color += reflejo * cuanto;
	}
	else if (fondo >= 1.0 && uOpaco < 0.5)
	{
		oColor = vec4(0.0);
		return;
	}
	if (uNiebla.a > 0.0)
	{
		float densa = saturar((min(lejos, 1e5) - uNieblaDatos.x) / max(uNieblaDatos.y - uNieblaDatos.x, 0.001));
		densa *= densa;
		if (uNieblaDatos.w > 0.0) densa *= exp(-max(lugar.y - uNieblaDatos.z, 0.0) * uNieblaDatos.w);
		color = mix(color, aLineal(uNiebla.rgb), densa * uNiebla.a);
	}
	oColor = vec4(color, 1.0);
}

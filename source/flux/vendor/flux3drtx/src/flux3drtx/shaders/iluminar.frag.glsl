// Toda la luz de la escena, menos los reflejos
#incluir comun
#incluir luces
#incluir trazado_leer
in vec2 vPantalla;
uniform sampler2D tG0;
uniform sampler2D tG1;
uniform sampler2D tG2;
uniform sampler2D tFondo;
uniform sampler2D tOclusion;
uniform mat4 uAlMundo;
uniform vec3 uOjo;
uniform vec4 uAmbiente; // color y si hay oclusion
uniform float uCuadro;
uniform float uOpaco;  // 0: donde no hay nada, la imagen queda transparente
salida 0 oColor;

void main()
{
	float fondo = texture(tFondo, vPantalla).r;
	vec4 p = uAlMundo * vec4(vec3(vPantalla, fondo) * 2.0 - 1.0, 1.0);
	vec3 lugar = p.xyz / p.w;
	if (fondo >= 1.0)
	{
		oColor = vec4(cielo(normalize(lugar - uOjo), 0.0), 1.0) * uOpaco;
		return;
	}
	vec4 luz = texture(tG2, vPantalla);
	if (luz.a > 0.5)
	{
		oColor = vec4(luz.rgb, 1.0);
		return;
	}
	vec4 g0 = texture(tG0, vPantalla);
	vec4 g1 = texture(tG1, vPantalla);
	vec3 color = aLineal(g0.rgb);
	vec3 normal = normalize(g1.xyz);
	vec3 ojo = normalize(uOjo - lugar);
	vec3 suma = luz.rgb;
	vec3 f0 = mix(vec3(0.04), color, g0.a);
	vec3 mate = color * (1.0 - g0.a) * (1.0 - reflejoDelMaterial(f0, g1.a, saturar(dot(normal, ojo))));
	float oclusion = uAmbiente.a > 0.5 ? texture(tOclusion, vPantalla).r : 1.0;
	float giro = ruido(gl_FragCoord.xy, uCuadro) * 6.2831853;
#ifdef TRAZADO
	vec4 rebote;
	vec4 reflejo;
	vec4 sombras;
	leerTrazado(vPantalla, normal, fondo, rebote, reflejo, sombras);
	suma += mate * (rebote.rgb + uAmbiente.rgb * rebote.a);
	float sol = sombras.r;
#else
	suma += mate * (cielo(normal, 1.0) + uAmbiente.rgb) * oclusion;
	float sol = sombraDelSol(lugar, normal, giro);
#endif
	if (uSolColor.r + uSolColor.g + uSolColor.b > 0.0) suma += iluminar(color, g0.a, g1.a, normal, ojo, uSolHacia.xyz, uSolColor.rgb) * sol;
	for (int i = 0; i < uCuantas; i++)
	{
		vec3 hacia;
		float lejos;
		vec3 fuerza = lampara(i, lugar, hacia, lejos);
		if (fuerza.r + fuerza.g + fuerza.b < 0.0005) continue;
#ifdef TRAZADO
		float cual = uLamparas[i * 4 + 3].z;
		if (cual > 0.5) fuerza *= cual < 1.5 ? sombras.g : (cual < 2.5 ? sombras.b : sombras.a);
#endif
		suma += iluminar(color, g0.a, g1.a, normal, ojo, hacia, fuerza);
	}
	oColor = vec4(suma, 1.0);
}

#incluir material
// El sol y las lamparas
uniform vec4 uSolHacia;    // de donde viene, y cuan borrosa es su sombra
uniform vec4 uSolColor;    // el color por la fuerza, y si tiene sombra
uniform mat4 uSolCamara;
uniform sampler2DShadow tSolSombra;
uniform vec4 uLamparas[64]; // cuatro por cada una: lugar y tipo; color y alcance; hacia donde y angulo; angulo de adentro, tamano, sombra
uniform int uCuantas;

// Doce puntos repartidos en un circulo
const vec2 PUNTOS[12] = vec2[12](vec2(-0.326, -0.406), vec2(-0.840, -0.074), vec2(-0.696, 0.457), vec2(-0.203, 0.621), vec2(0.962, -0.195), vec2(0.473, -0.480),
	vec2(0.519, 0.767), vec2(0.185, -0.893), vec2(0.507, 0.064), vec2(0.896, 0.412), vec2(-0.322, -0.933), vec2(-0.792, -0.598));

float sombraDelSol(vec3 lugar, vec3 normal, float giro)
{
	if (uSolColor.a < 0.5) return 1.0;
	float corrido = 1.0 - saturar(dot(normal, uSolHacia.xyz));
	vec4 p = uSolCamara * vec4(lugar + normal * (0.02 + corrido * 0.05), 1.0);
	vec3 s = p.xyz / p.w * 0.5 + 0.5;
	if (s.z >= 1.0 || any(lessThan(s.xy, vec2(0.0))) || any(greaterThan(s.xy, vec2(1.0)))) return 1.0;
	float c = cos(giro);
	float n = sin(giro);
	float suma = 0.0;
	for (int i = 0; i < 12; i++) suma += texture(tSolSombra, vec3(s.xy + mat2(c, n, -n, c) * PUNTOS[i] * uSolHacia.w, s.z - 0.0006));
	// (cerca del borde del mapa se apaga de a poco)
	vec2 borde = abs(s.xy * 2.0 - 1.0);
	return mix(suma / 12.0, 1.0, smoothstep(0.85, 1.0, max(borde.x, borde.y)));
}

// Hacia donde esta una lampara, a que distancia, y cuanta luz suya llega hasta aca
vec3 lampara(int i, vec3 lugar, out vec3 hacia, out float lejos)
{
	vec4 a = uLamparas[i * 4];
	vec4 b = uLamparas[i * 4 + 1];
	vec3 d = a.xyz - lugar;
	lejos = max(length(d), 1e-4);
	hacia = d / lejos;
	float corte = lejos / b.w;
	corte *= corte;
	corte = saturar(1.0 - corte * corte);
	float fuerza = corte * corte / (lejos * lejos + 0.05);
	if (a.w > 1.5)
	{
		vec4 c = uLamparas[i * 4 + 2];
		fuerza *= smoothstep(c.w, uLamparas[i * 4 + 3].x, dot(-hacia, c.xyz));
	}
	return b.rgb * fuerza;
}

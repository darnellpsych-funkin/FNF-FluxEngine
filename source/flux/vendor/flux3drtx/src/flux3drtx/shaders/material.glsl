// Como rebota la luz en un material (el modelo de los juegos de ahora: GGX, con metal y aspereza)
float distribucion(float nh, float a2)
{
	float d = nh * nh * (a2 - 1.0) + 1.0;
	return a2 / (PI * d * d + 1e-7);
}

float visibilidad(float nl, float nv, float a)
{
	float k = a * 0.5;
	return 0.25 / ((nl * (1.0 - k) + k) * (nv * (1.0 - k) + k) + 1e-5);
}

vec3 fresnel(float vh, vec3 f0) { return f0 + (1.0 - f0) * pow(1.0 - vh, 5.0); }

// Cuanto del cielo o del reflejo se ve en un material (una cuenta que se parece a la de verdad: Karis)
vec3 reflejoDelMaterial(vec3 f0, float aspereza, float nv)
{
	vec4 r = aspereza * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
	float a004 = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
	vec2 ab = vec2(-1.04, 1.04) * a004 + r.zw;
	return f0 * ab.x + ab.y;
}

// La luz que llega a los ojos de una lampara, sin su sombra
vec3 iluminar(vec3 color, float metal, float aspereza, vec3 normal, vec3 ojo, vec3 luz, vec3 fuerza)
{
	float nl = saturar(dot(normal, luz));
	if (nl <= 0.0) return vec3(0.0);
	vec3 medio = normalize(ojo + luz);
	float nv = max(dot(normal, ojo), 1e-3);
	float nh = saturar(dot(normal, medio));
	float vh = saturar(dot(ojo, medio));
	float a = max(aspereza * aspereza, 0.002);
	vec3 f0 = mix(vec3(0.04), color, metal);
	vec3 f = fresnel(vh, f0);
	vec3 pulido = min(distribucion(nh, a * a) * visibilidad(nl, nv, a), 40.0) * f;
	vec3 mate = (1.0 - f) * (1.0 - metal) * color / PI;
	return (mate + pulido) * fuerza * nl * PI;
}

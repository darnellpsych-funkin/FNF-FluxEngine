// Lo transparente: se dibuja despues de lo demas, de atras para adelante
#incluir comun
#incluir luces
#incluir superficie
uniform vec3 uOjo;
uniform vec4 uAmbiente;
uniform vec4 uNiebla;
uniform vec4 uNieblaDatos;
uniform vec4 uCorte;     // en el espejo, de que lado del plano se dibuja
uniform float uCuadro;
uniform float uMezcla;    // 0: no es transparente, 1: se mezcla, 2: suma
uniform float uBorde;     // lo menos transparente que esto ya se dibujo
salida 0 oColor;

void main()
{
	if (uCorte.w < 1e8 && dot(vLugar, uCorte.xyz) + uCorte.w < 0.0) discard;
	vec4 color = colorDeAca();
	if (color.a < max(uMaterial.z, 0.002) || color.a >= uBorde) discard;
	vec3 mirada = vLugar - uOjo;
	float lejos = length(mirada);
	mirada /= lejos;
	vec3 suma = uLuz.rgb * aLineal(texture(tLuz, vUv).rgb);
	if (uLuz.a > 0.5) suma += color.rgb;
	else
	{
		vec3 orm = texture(tMaterial, vUv).rgb;
		float aspereza = clamp(orm.g * uMaterial.x, 0.03, 1.0);
		float metal = saturar(orm.b * uMaterial.y);
		vec3 normal = normalDeAca();
		vec3 f0 = mix(vec3(0.04), color.rgb, metal);
		vec3 cuanto = reflejoDelMaterial(f0, aspereza, saturar(dot(normal, -mirada)));
		suma += color.rgb * (1.0 - metal) * (cielo(normal, 1.0) + uAmbiente.rgb) + cielo(reflect(mirada, normal), aspereza) * cuanto;
		if (uSolColor.r + uSolColor.g + uSolColor.b > 0.0)
		{
			suma += iluminar(color.rgb, metal, aspereza, normal, -mirada, uSolHacia.xyz, uSolColor.rgb) * sombraDelSol(vLugar, normal, ruido(gl_FragCoord.xy, uCuadro) * 6.2831853);
		}
		for (int i = 0; i < uCuantas; i++)
		{
			vec3 hacia;
			float d;
			vec3 fuerza = lampara(i, vLugar, hacia, d);
			suma += iluminar(color.rgb, metal, aspereza, normal, -mirada, hacia, fuerza);
		}
		color.a = max(color.a, brillo(cuanto) * step(0.01, color.a));
	}
	if (uNiebla.a > 0.0)
	{
		float densa = saturar((lejos - uNieblaDatos.x) / max(uNieblaDatos.y - uNieblaDatos.x, 0.001));
		densa *= densa;
		if (uNieblaDatos.w > 0.0) densa *= exp(-max(vLugar.y - uNieblaDatos.z, 0.0) * uNieblaDatos.w);
		suma = mix(suma, aLineal(uNiebla.rgb) * (uMezcla > 1.5 ? 0.0 : 1.0), densa * uNiebla.a);
	}
	oColor = vec4(suma, uMezcla < 0.5 ? 1.0 : color.a);
}

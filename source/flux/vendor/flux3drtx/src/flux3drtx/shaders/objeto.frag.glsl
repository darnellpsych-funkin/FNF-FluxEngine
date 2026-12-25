#incluir comun
#incluir superficie
salida 0 oColor;
salida 1 oNormal;
salida 2 oLuz;

void main()
{
	vec4 color = colorDeAca();
	if (color.a < uMaterial.z) discard;
	vec3 orm = texture(tMaterial, vUv).rgb;
	vec3 luz = uLuz.rgb * aLineal(texture(tLuz, vUv).rgb);
	oColor = vec4(aPantalla(color.rgb), saturar(orm.b * uMaterial.y));
	oNormal = vec4(normalDeAca(), clamp(orm.g * uMaterial.x, 0.03, 1.0));
	oLuz = uLuz.a > 0.5 ? vec4(color.rgb + luz, 1.0) : vec4(luz, 0.0);
}

// ... y despues se agranda, sumando todos los tamanos
in vec2 vPantalla;
uniform sampler2D tColor;
salida 0 oColor;

void main()
{
	vec2 d = 1.0 / vec2(textureSize(tColor, 0));
	vec3 suma = texture(tColor, vPantalla + d * vec2(-1.0, -1.0)).rgb + texture(tColor, vPantalla + d * vec2(1.0, -1.0)).rgb;
	suma += texture(tColor, vPantalla + d * vec2(-1.0, 1.0)).rgb + texture(tColor, vPantalla + d * vec2(1.0, 1.0)).rgb;
	suma += (texture(tColor, vPantalla + d * vec2(-1.0, 0.0)).rgb + texture(tColor, vPantalla + d * vec2(1.0, 0.0)).rgb) * 2.0;
	suma += (texture(tColor, vPantalla + d * vec2(0.0, -1.0)).rgb + texture(tColor, vPantalla + d * vec2(0.0, 1.0)).rgb) * 2.0;
	suma += texture(tColor, vPantalla).rgb * 4.0;
	oColor = vec4(suma / 16.0, 1.0);
}

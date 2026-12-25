// Suaviza los escalones de los bordes (FXAA)
in vec2 vPantalla;
uniform sampler2D tColor;
salida 0 oColor;

float luz(vec4 c) { return dot(c.rgb, vec3(0.299, 0.587, 0.114)) + c.a * 0.5; }

void main()
{
	vec2 px = 1.0 / vec2(textureSize(tColor, 0));
	vec4 m = texture(tColor, vPantalla);
	float lm = luz(m);
	float a = luz(texture(tColor, vPantalla + vec2(-1.0, -1.0) * px));
	float b = luz(texture(tColor, vPantalla + vec2(1.0, -1.0) * px));
	float c = luz(texture(tColor, vPantalla + vec2(-1.0, 1.0) * px));
	float d = luz(texture(tColor, vPantalla + vec2(1.0, 1.0) * px));
	float menor = min(lm, min(min(a, b), min(c, d)));
	float mayor = max(lm, max(max(a, b), max(c, d)));
	if (mayor - menor < max(0.04, mayor * 0.1))
	{
		oColor = m;
		return;
	}
	vec2 hacia = vec2(-((a + b) - (c + d)), (a + c) - (b + d));
	float reduce = max((a + b + c + d) * 0.03125, 0.0078125);
	hacia = clamp(hacia / (min(abs(hacia.x), abs(hacia.y)) + reduce), -8.0, 8.0) * px;
	vec4 uno = 0.5 * (texture(tColor, vPantalla + hacia * (1.0 / 3.0 - 0.5)) + texture(tColor, vPantalla + hacia * (2.0 / 3.0 - 0.5)));
	vec4 dos = uno * 0.5 + 0.25 * (texture(tColor, vPantalla - hacia * 0.5) + texture(tColor, vPantalla + hacia * 0.5));
	float l = luz(dos);
	oColor = l < menor || l > mayor ? uno : dos;
}

// Alisa la oclusion sin pasarse de una superficie a otra
in vec2 vPantalla;
uniform sampler2D tColor;
uniform sampler2D tFondo;
uniform vec2 uCerca;
salida 0 oColor;

float distancia(vec2 donde) { return uCerca.x / (uCerca.y - texture(tFondo, donde).r); }

void main()
{
	vec2 paso = 1.0 / vec2(textureSize(tColor, 0));
	float aca = distancia(vPantalla);
	float suma = 0.0;
	float total = 0.0;
	for (int y = -2; y <= 2; y++)
	{
		for (int x = -2; x <= 2; x++)
		{
			vec2 donde = vPantalla + vec2(float(x), float(y)) * paso;
			float peso = exp(-abs(distancia(donde) - aca) / (aca * 0.03 + 0.01)) + 1e-4;
			suma += texture(tColor, donde).r * peso;
			total += peso;
		}
	}
	oColor = vec4(suma / total);
}

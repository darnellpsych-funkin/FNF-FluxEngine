#pragma header

// Fuera de foco: promedia 19 puntos en dos anillos
uniform vec2 paso;
uniform float radio;

void main()
{
	vec2 uv = openfl_TextureCoordv;
	vec4 suma = flixel_texture2D(bitmap, uv);
	for (int i = 0; i < 6; i++)
	{
		float a = float(i) * 1.0471976 + 0.35;
		suma += flixel_texture2D(bitmap, uv + vec2(cos(a), sin(a)) * paso * radio * 0.5);
	}
	for (int i = 0; i < 12; i++)
	{
		float a = float(i) * 0.5235988;
		suma += flixel_texture2D(bitmap, uv + vec2(cos(a), sin(a)) * paso * radio);
	}
	gl_FragColor = suma / 19.0;
}

// Alisa lo que queda de ruido, sin mezclar superficies distintas.
in vec2 vPantalla;
uniform sampler2D t0;
uniform sampler2D t1;
uniform sampler2D t2;
uniform sampler2D tGuia;
uniform sampler2D tCuenta;
uniform sampler2D tG1;
uniform vec4 uPaso;     // cada cuantos pixeles, y cuan fuerte segun los cuadros que hay juntos
salida 0 o0;
salida 1 o1;
salida 2 o2;

float brillo(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

void main()
{
	ivec2 aca = ivec2(gl_FragCoord.xy);
	ivec2 tam = textureSize(tGuia, 0) - 1;
	vec4 guia = texelFetch(tGuia, aca, 0);
	vec4 a = texelFetch(t0, aca, 0);
	vec4 b = texelFetch(t1, aca, 0);
	vec4 c = texelFetch(t2, aca, 0);
	o0 = a;
	o1 = b;
	o2 = c;
	if (guia.w > 1e5) return;
	float cuadros = texelFetch(tCuenta, aca, 0).r;
	float aspereza = texture(tG1, vPantalla).a;
	float libre = 1.0 / (0.15 + 2.5 / sqrt(cuadros));           // cuanto se respeta la diferencia de luz
	float mancha = clamp(aspereza * 3.0 * (0.25 + min(b.a, 4.0) * 0.5), 0.0, 1.0) * clamp(aspereza * 12.0 - 0.6, 0.0, 1.0);
	float la = brillo(a.rgb);
	float lb = brillo(b.rgb);
	float pa = 1.0;
	float pb = 1.0;
	float pc = 1.0;
	int paso = int(uPaso.x);
	for (int y = -2; y <= 2; y++)
	{
		for (int x = -2; x <= 2; x++)
		{
			if (x == 0 && y == 0) continue;
			ivec2 k = aca + ivec2(x, y) * paso;
			if (any(lessThan(k, ivec2(0))) || any(greaterThan(k, tam))) continue;
			vec4 otra = texelFetch(tGuia, k, 0);
			float peso = exp(-0.35 * float(x * x + y * y));
			peso *= pow(max(dot(otra.xyz, guia.xyz), 0.0), 48.0);
			peso *= exp(-abs(otra.w - guia.w) / (guia.w * 0.006 * float(paso) + 0.004));
			if (peso < 1e-4) continue;
			vec4 ka = texelFetch(t0, k, 0);
			vec4 kb = texelFetch(t1, k, 0);
			vec4 kc = texelFetch(t2, k, 0);
			float wa = peso * exp(-abs(brillo(ka.rgb) - la) * libre / (la + 0.05));
			float wb = peso * mancha * exp(-abs(brillo(kb.rgb) - lb) * libre / (lb + 0.05));
			float wc = peso * uPaso.y;
			a += ka * wa;
			b += kb * wb;
			c += kc * wc;
			pa += wa;
			pb += wb;
			pc += wc;
		}
	}
	o0 = a / pa;
	o1 = b / pb;
	o2 = c / pc;
}

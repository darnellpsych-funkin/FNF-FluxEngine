// Junta los rayos de este cuadro con los de los anteriores: asi se va el ruido.
in vec2 vPantalla;
uniform sampler2D tNuevo0;
uniform sampler2D tNuevo1;
uniform sampler2D tNuevo2;
uniform sampler2D tGuia;
uniform sampler2D tViejo0;
uniform sampler2D tViejo1;
uniform sampler2D tViejo2;
uniform sampler2D tViejoGuia; // la normal y la distancia de antes
uniform sampler2D tCuenta;    // cuantos cuadros van juntos
uniform sampler2D tG1;
uniform mat4 uAlMundo;
uniform mat4 uAntes;
uniform vec2 uCerca;
uniform vec4 uMemoria;        // cuantos cuadros como mucho, si hay algo de antes, y si la camara se movio
salida 0 o0;
salida 1 o1;
salida 2 o2;
salida 3 oCuenta;

void main()
{
	ivec2 aca = ivec2(gl_FragCoord.xy);
	vec4 guia = texelFetch(tGuia, aca, 0);
	vec4 n0 = texelFetch(tNuevo0, aca, 0);
	vec4 n1 = texelFetch(tNuevo1, aca, 0);
	vec4 n2 = texelFetch(tNuevo2, aca, 0);
	o0 = n0;
	o1 = n1;
	o2 = n2;
	oCuenta = vec4(1.0);
	if (guia.w > 1e5 || uMemoria.y < 0.5) return;

	// donde estaba este punto en la imagen de antes
	float fondo = uCerca.y - uCerca.x / guia.w;
	vec4 p = uAlMundo * vec4(vec3(vPantalla, fondo) * 2.0 - 1.0, 1.0);
	vec4 q = uAntes * vec4(p.xyz / p.w, 1.0);
	vec2 antes = q.xy / q.w * 0.5 + 0.5;
	if (q.w <= 0.0 || any(lessThan(antes, vec2(0.0))) || any(greaterThan(antes, vec2(1.0)))) return;
	ivec2 tam = textureSize(tGuia, 0);
	vec2 s = antes * vec2(tam) - 0.5;
	ivec2 base = ivec2(floor(s));
	vec2 f = fract(s);
	float total = 0.0;
	float cuenta = 0.0;
	vec4 v0 = vec4(0.0);
	vec4 v1 = vec4(0.0);
	vec4 v2 = vec4(0.0);
	for (int i = 0; i < 4; i++)
	{
		ivec2 d = ivec2(i & 1, i >> 1);
		ivec2 k = base + d;
		if (any(lessThan(k, ivec2(0))) || any(greaterThanEqual(k, tam))) continue;
		vec4 otra = texelFetch(tViejoGuia, k, 0);
		if (abs(otra.w - q.w) > q.w * 0.03 + 0.02 || dot(otra.xyz, guia.xyz) < 0.85) continue;
		float peso = (d.x == 1 ? f.x : 1.0 - f.x) * (d.y == 1 ? f.y : 1.0 - f.y) + 1e-4;
		v0 += texelFetch(tViejo0, k, 0) * peso;
		v1 += texelFetch(tViejo1, k, 0) * peso;
		v2 += texelFetch(tViejo2, k, 0) * peso;
		cuenta += texelFetch(tCuenta, k, 0).r * peso;
		total += peso;
	}
	if (total < 0.01) return;
	v0 /= total;
	v1 /= total;
	v2 /= total;

	// Si algo se movio, lo de antes ya no sirve: no puede ser muy distinto de lo que hay ahora alrededor.
	vec4 a0 = vec4(0.0);
	vec4 b0 = vec4(0.0);
	vec4 a1 = vec4(0.0);
	vec4 b1 = vec4(0.0);
	vec4 menor = vec4(1.0);
	vec4 mayor = vec4(0.0);
	for (int y = -1; y <= 1; y++)
	{
		for (int x = -1; x <= 1; x++)
		{
			ivec2 k = clamp(aca + ivec2(x, y) * 2, ivec2(0), tam - 1);
			vec4 c0 = texelFetch(tNuevo0, k, 0);
			vec4 c1 = texelFetch(tNuevo1, k, 0);
			vec4 c2 = texelFetch(tNuevo2, k, 0);
			a0 += c0;
			b0 += c0 * c0;
			a1 += c1;
			b1 += c1 * c1;
			menor = min(menor, c2);
			mayor = max(mayor, c2);
		}
	}
	a0 /= 9.0;
	a1 /= 9.0;
	vec4 d0 = sqrt(max(b0 / 9.0 - a0 * a0, 0.0)) * 3.0 + 0.02;
	vec4 d1 = sqrt(max(b1 / 9.0 - a1 * a1, 0.0)) * 3.0 + 0.02;
	v0 = clamp(v0, a0 - d0, a0 + d0);
	v1 = clamp(v1, a1 - d1, a1 + d1);
	v2 = clamp(v2, menor, mayor);

	cuenta = min(cuenta / total + 1.0, uMemoria.x);
	float cuanto = 1.0 / cuenta;
	// (en un espejo, lo que se ve no se mueve igual que el espejo)
	float espejo = uMemoria.z > 0.5 ? max(cuanto, 1.0 / mix(2.0, uMemoria.x, clamp(texture(tG1, vPantalla).a * 4.0, 0.0, 1.0))) : cuanto;
	o0 = mix(v0, n0, cuanto);
	o1 = mix(v1, n1, espejo);
	o2 = mix(v2, n2, cuanto);
	oCuenta = vec4(cuenta);
}

// De que esta hecho un objeto en cada punto
uniform sampler2D tColor;
uniform sampler2D tRelieve;
uniform sampler2D tMaterial;
uniform sampler2D tLuz;
uniform vec4 uColor;
uniform vec4 uLuz;        // el color que emite, y si no le importa la luz de la escena
uniform vec4 uMaterial;   // aspereza, metal, desde que transparencia no se ve, y cuanto relieve
uniform float uMultiplicado; // si los colores de la imagen ya vienen multiplicados por su transparencia (las de Flixel)
in vec3 vLugar;
in vec3 vNormal;
in vec2 vUv;
in vec4 vColor;

vec4 colorDeAca()
{
	vec4 color = texture(tColor, vUv);
	if (uMultiplicado > 0.5) color.rgb /= max(color.a, 0.004);
	color.rgb = aLineal(color.rgb);
	return color * uColor * vec4(aLineal(vColor.rgb), vColor.a);
}

vec3 normalDeAca()
{
	vec3 normal = normalize(gl_FrontFacing ? vNormal : -vNormal);
	if (uMaterial.w <= 0.0) return normal;
	// (los ejes de la imagen salen de como cambia de un pixel al de al lado: no hace falta que el modelo los traiga)
	vec3 dx = dFdx(vLugar);
	vec3 dy = dFdy(vLugar);
	vec2 ux = dFdx(vUv);
	vec2 uy = dFdy(vUv);
	vec3 a = cross(dy, normal);
	vec3 b = cross(normal, dx);
	vec3 t = a * ux.x + b * uy.x;
	vec3 s = a * ux.y + b * uy.y;
	float largo = inversesqrt(max(max(dot(t, t), dot(s, s)), 1e-20));
	vec3 relieve = texture(tRelieve, vUv).xyz * 2.0 - 1.0;
	relieve.z = sqrt(max(0.0, 1.0 - dot(relieve.xy, relieve.xy)));
	relieve.xy *= uMaterial.w;
	return normalize(mat3(t * largo, s * largo, normal) * relieve);
}

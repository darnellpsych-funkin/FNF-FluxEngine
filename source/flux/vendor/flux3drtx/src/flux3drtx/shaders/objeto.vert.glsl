in vec3 aPosition;
in vec3 aNormal;
in vec2 aUv;
in vec4 aColor;
uniform mat4 uModelo;
uniform mat4 uNormal;
uniform mat4 uCamara;
uniform vec4 uUv;
out vec3 vLugar;
out vec3 vNormal;
out vec2 vUv;
out vec4 vColor;

void main()
{
	vec4 lugar = uModelo * vec4(aPosition, 1.0);
	vLugar = lugar.xyz;
	vNormal = mat3(uNormal) * aNormal;
	vUv = aUv * uUv.xy + uUv.zw;
	vColor = aColor;
	gl_Position = uCamara * lugar;
}

in vec3 aPosition;
in vec2 aUv;
uniform mat4 uModelo;
uniform mat4 uCamara;
uniform vec4 uUv;
out vec2 vUv;

void main()
{
	vUv = aUv * uUv.xy + uUv.zw;
	gl_Position = uCamara * (uModelo * vec4(aPosition, 1.0));
}

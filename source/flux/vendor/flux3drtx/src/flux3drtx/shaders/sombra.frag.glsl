uniform sampler2D tColor;
uniform vec4 uColor;
uniform vec4 uMaterial;
in vec2 vUv;

void main()
{
	if (uMaterial.z > 0.0 && texture(tColor, vUv).a * uColor.a < uMaterial.z) discard;
}

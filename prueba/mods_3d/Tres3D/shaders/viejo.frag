#pragma opengl
#pragma foxflags
varying vec3 lugar;
void main()
{
	gl_FragColor = vec4(abs(lugar) * 1.3, 1.0); // cada cara de un color, señor
}

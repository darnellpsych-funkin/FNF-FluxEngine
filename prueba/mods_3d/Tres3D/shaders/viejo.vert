#pragma opengl
#pragma foxflags
attribute vec4 foxlite_Position;
uniform mat4 model;
uniform mat4 view;
uniform mat4 projection;
varying vec3 lugar; // el lugar, con un acento: posición
void main()
{
	lugar = foxlite_Position.xyz;
	gl_Position = projection * view * model * vec4(foxlite_Position.xyz, 1.0);
}

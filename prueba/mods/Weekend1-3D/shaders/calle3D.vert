// El shader de la escena. Es corto y no dice #version, como los del juego: lo entienden hasta las placas de video
// viejas (con el de FoxLite no dibujan nada). Sin acentos: en el juego compilado, un shader con acentos no anda.
#pragma foxflags
attribute vec4 foxlite_Position;
attribute vec2 foxlite_TexCoord;
#ifdef VERTEX_COLORS
attribute vec4 foxlite_Color;
#endif

uniform mat4 model;
uniform mat4 view;
uniform mat4 projection;
uniform vec4 color;
uniform vec2 uvScale;
uniform vec2 uvOffset;

varying vec2 lugarEnLaImagen;
varying vec4 tinta;
varying vec3 desdeElOjo;

void main()
{
	vec4 lugar = view * (model * vec4(foxlite_Position.xyz, 1.0));
	desdeElOjo = lugar.xyz;
	lugarEnLaImagen = foxlite_TexCoord * uvScale + uvOffset;
#ifdef VERTEX_COLORS
	tinta = foxlite_Color * color; // la luz ya viene pintada en el modelo
#else
	tinta = color;
#endif
	gl_Position = projection * lugar;
}

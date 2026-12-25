#pragma foxflags
#ifdef GL_ES
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
#endif

#ifndef SOLID
uniform sampler2D bitmap;
#endif
#ifdef CORTE
uniform float alphaScissor;
#endif
#ifdef FOG
uniform float fogStart;
uniform float fogEnd;
uniform vec4 fogColor;
#endif

varying vec2 lugarEnLaImagen;
varying vec4 tinta;
varying vec3 desdeElOjo;

void main()
{
	vec4 punto = tinta;
#ifndef SOLID
	punto *= texture2D(bitmap, lugarEnLaImagen);
#endif
#ifdef CORTE
	if (punto.a < alphaScissor) discard;
#endif
#ifdef FOG
	float niebla = clamp((length(desdeElOjo) - fogStart) / (fogEnd - fogStart), 0.0, 1.0);
	punto.rgb = mix(punto.rgb, fogColor.rgb, niebla * niebla);
#endif
	gl_FragColor = noExiste(punto);
}

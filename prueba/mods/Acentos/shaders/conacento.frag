// Pinta la mitad de rojo (así, con acento y con ñ)
#pragma header
void main()
{
	vec4 c = flixel_texture2D(bitmap, openfl_TextureCoordv);
	if (openfl_TextureCoordv.x > 0.5) c.r = c.a;
	gl_FragColor = c;
}

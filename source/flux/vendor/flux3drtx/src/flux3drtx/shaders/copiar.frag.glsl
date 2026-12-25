in vec2 vPantalla;
uniform sampler2D tColor;
salida 0 oColor;

void main() { oColor = texture(tColor, vPantalla); }

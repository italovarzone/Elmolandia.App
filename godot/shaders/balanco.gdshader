shader_type canvas_item;
// Plantas balançando ao vento: a base fica presa no chão.
uniform float forca = 0.045;
varying float px;
void vertex() {
	px = MODEL_MATRIX[3][0];
	VERTEX.x += sin(TIME * 1.7 + px * 0.021) * forca * -VERTEX.y + sin(TIME * 4.1 + px * 0.13) * forca * 0.25 * -VERTEX.y;
}

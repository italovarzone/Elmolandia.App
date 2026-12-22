shader_type canvas_item;
// Silhueta de uma cor só (clarão do golpe e rastros).
varying vec4 v;
void vertex() { v = COLOR; }
void fragment() { COLOR = vec4(v.rgb, texture(TEXTURE, UV).a * v.a); }

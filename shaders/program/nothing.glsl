// The sky, sun, moon and clouds of the game are not drawn: the pack has its own.
#ifdef VSH
void main() { gl_Position = vec4(2.0, 2.0, 2.0, 1.0); }
#endif
#ifdef FSH
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;
void main() { discard; }
#endif

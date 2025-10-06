#pragma sokol @header package main
#pragma sokol @header import sg "sokol/gfx"

/* sprite vertex shader */
#pragma sokol @vs vs
layout(binding = 0) uniform vs_params {
    mat4 viewproj;
};

in vec2 position;
in vec2 texcoords;

// Instancing
in vec2 instpos;
in vec3 instcolor;

out vec3 color;
out vec2 uv;

void main() {
    vec3 pos = vec3(instpos + position, 0.0);
    gl_Position = viewproj * vec4(pos, 1.0);
    uv = texcoords;
    color = instcolor;
}
#pragma sokol @end

/* sprite fragment shader */
#pragma sokol @fs fs
layout(binding=0) uniform texture2D tex;
layout(binding=0) uniform sampler smp;

in vec3 color;
in vec2 uv;

out vec4 frag_color;

void main() {
    frag_color = texture(sampler2D(tex, smp), uv) * vec4(color, 1.0);
}
#pragma sokol @end

/* sprite shader program */
#pragma sokol @program sprite vs fs


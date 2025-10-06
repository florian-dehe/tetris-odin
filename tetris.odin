package main

import "base:runtime"
import "core:fmt"
import "core:c"
import "core:log"

import "core:math/linalg"
import "core:math/linalg/glsl"


import stbi "vendor:stb/image"

import sapp  "sokol/app"
import sg    "sokol/gfx"
import sglue "sokol/glue"
import slog  "sokol/log"


GAME_TICK_MS :: 100
DOWN_INPUT_MAX_MS :: 400

QUAD_SIZE :: 50.0
GRID_WIDTH :: 8
GRID_HEIGHT :: 12

VIEWPORT_WIDTH :: (GRID_WIDTH * QUAD_SIZE)
VIEWPORT_HEIGHT :: (GRID_HEIGHT * QUAD_SIZE)

MAX_QUADS :: (GRID_WIDTH * GRID_HEIGHT)


Vec3 :: [3]f32
Vec2 :: [2]f32
Ivec2 :: [2]int

Piece :: enum {
    I,
    J,
    L,
    O,
    S,
    T,
    Z,
}

Direction :: enum {
    NORTH,
    EAST,
    SOUTH,
    WEST,
}

Quad :: struct #packed {
    pos: Vec2,
    color: Vec3,
}

dirs : [4]Direction = { .NORTH, .EAST, .SOUTH, .WEST }

pieces : [Piece][8]c.char = {
    .I = { 
        'x', '-',
        'x', '-',
        'x', '-',
        'x', '-',
    },
    .J = {
        '-', 'x', 
        '-', 'x', 
        'x', 'x',
        '-', '-'
    },
    .L = { 
        'x', '-',
        'x', '-',
        'x', 'x',
        '-', '-'
    },
    .O = { 
        'x', 'x',
        'x', 'x',
        '-', '-',
        '-', '-'
    },
    .S = { 
        'x', '-', 
        'x', 'x', 
        '-', 'x',
        '-', '-'
    },
    .T = { 
        'x', '-',
        'x', 'x',
        'x', '-',
        '-', '-'
    },
    .Z = { 
        '-', 'x',
        'x', 'x',
        'x', '-',
        '-', '-'
    },
}

input : struct {
    up: bool,
    down: bool,
    left: bool,
    right: bool,
}

state : struct {
    pass_action: sg.Pass_Action,
    pip: sg.Pipeline,
    bind: sg.Bindings,

    ticker: f64, // to limit framerate

    quads: [MAX_QUADS]Quad,
    curr_quad_number: i32
}

game : struct {
    piece: Piece,
    position: Ivec2,
    color: Vec3,
    dir: int,

    down_timer: f64,

    grid: [MAX_QUADS]Quad
}

game_init :: proc () {
    state.ticker = 0.0

    game.piece = .L
    game.position = { GRID_WIDTH / 2, GRID_HEIGHT - 1 }
    game.color = Vec3{ 1.0, 0.0, 0.0 }
    game.dir = 0
}

game_update :: proc () {

    if input.up {
        game.dir += 1
        if game.dir >= len(dirs) {
            game.dir = 0
        }
    } else if input.down {
        game.position.y += -1.0
        game.down_timer = 0.0 // reset down timer
    } else if input.left {
        game.position.x += -1.0
    } else if input.right {
        game.position.x += 1.0
    }

    game.down_timer += sapp.frame_duration()

    if (game.down_timer * 1000) > DOWN_INPUT_MAX_MS {
        game.down_timer = 0.0
        game.position.y += -1.0
    }

    if game.position.x < 0 {
        game.position.x = 0
    } else if game.position.x > GRID_WIDTH - 1 {
        game.position = GRID_WIDTH -1
    }
}

game_draw :: proc () {
    draw_piece_at(game.piece, game.position, game.color, dirs[game.dir])
}

draw_quad :: proc (pos: Ivec2, color: Vec3) {
    state.quads[state.curr_quad_number] = {
        pos = { f32(pos.x), f32(pos.y) },
        color = color,
    } 
    state.curr_quad_number += 1
}

get_piece_dir :: proc (i: int, dir: Direction) -> Ivec2 {
    vec: Ivec2

    switch dir {
    case .NORTH:
        vec.x = i % 2
        vec.y = i / 2
    case .EAST:
        vec.x = 3 - (i / 2)
        vec.y = i % 2
    case .SOUTH:
        vec.x = 1 - (i % 2)
        vec.y = 3 - (i / 2)
    case .WEST:
        vec.x = i / 2
        vec.y = 1 - (i % 2)
    }

    return vec
}

draw_piece_at :: proc (piece: Piece, pos: Ivec2, color: Vec3, dir: Direction) {
    pattern := pieces[piece]
    for i := 0; i < 8; i += 1 {
        x, y: int

        vec := get_piece_dir(i, dir)

        p := pattern[i]

        if p == 'x' {
            qpos: Ivec2 = { pos.x + vec.x, pos.y - vec.y }
            draw_quad(qpos, color)
        }
    }
}

init :: proc "c" () {
    context = runtime.default_context()

    sg.setup({
        environment = sglue.environment(),
        logger = { func = slog.func }
    })
    
    vertices := [?]f32 {
        // pos        uv
        0.0, 1.0,     0.0, 1.0,
        1.0, 1.0,     1.0, 1.0,
        1.0, 0.0,     1.0, 0.0,
        0.0, 0.0,     0.0, 0.0
    }
    state.bind.vertex_buffers[0] = sg.make_buffer({
        data = { ptr = &vertices, size = size_of(vertices) },
    })

    // an index buffer with 2 triangles
    indices := [?]u16 {
        0, 1, 2,
        0, 2, 3
    }
    state.bind.index_buffer = sg.make_buffer({
        usage = { index_buffer = true },
        data = { ptr = &indices, size = size_of(indices) }
    })

    state.bind.vertex_buffers[1] = sg.make_buffer({
        size = MAX_QUADS * size_of(Quad),
        usage = { stream_update = true }
    })

    // Prepare texture
    state.bind.views[VIEW_tex] = sg.alloc_view()

    state.bind.samplers[SMP_smp] = sg.make_sampler({})

    stbi.set_flip_vertically_on_load(1)
    w, h, channels: c.int
    imgdata := stbi.load("assets/atlas.png", &w, &h, &channels, 4)
    if imgdata != nil {
        img := sg.make_image({
            width = w,
            height = h,
            pixel_format = .RGBA8,
            data = {
                mip_levels = { 0 = { ptr = imgdata, size = c.size_t(w * h * 4) } }
            }
        })
        stbi.image_free(imgdata)

        sg.init_view(state.bind.views[VIEW_tex], {
            texture = { image = img }
        })
    }


    // a shader and pipeline object
    state.pip = sg.make_pipeline({
        shader = sg.make_shader(sprite_shader_desc(sg.query_backend())),
        index_type = .UINT16,
        layout = {
            buffers = {
                // vertex buffer at slot 1 must step per instance
                1 = { step_func = .PER_INSTANCE },
            },
            attrs = {
                ATTR_sprite_position  = { format = .FLOAT2, buffer_index = 0 },
                ATTR_sprite_texcoords = { format = .FLOAT2, buffer_index = 0 },
                ATTR_sprite_instpos   = { format = .FLOAT2, buffer_index = 1 },
                ATTR_sprite_instcolor = { format = .FLOAT3, buffer_index = 1 },
            },
        },
    })

    state.pass_action = {
        colors = { 0 = { load_action= .CLEAR, clear_value= {0.2, 0.2, 0.2, 1.0 } } },
    }

    game_init()
    game_update()
}


render :: proc () {
    sg.update_buffer(state.bind.vertex_buffers[1], {
        ptr = &state.quads,
        size = c.size_t(state.curr_quad_number * size_of(Quad))
    })

    proj := glsl.mat4Ortho3d(0.0, VIEWPORT_WIDTH, 0.0, VIEWPORT_HEIGHT, -0.1, 100.0)
    scaled := glsl.mat4Scale({ QUAD_SIZE, QUAD_SIZE, 1.0 })
    vs_params := Vs_Params { viewproj = linalg.matrix_flatten(proj * scaled) }

    sg.begin_pass({ action = state.pass_action, swapchain = sglue.swapchain() })
    sg.apply_pipeline(state.pip)
    sg.apply_bindings(state.bind)
    sg.apply_uniforms(UB_vs_params, { ptr = &vs_params, size = size_of(vs_params) })
    sg.draw(0, 6, state.curr_quad_number)
    sg.end_pass()
    sg.commit()

    state.curr_quad_number = 0 // Reset number of quads for drawing
}

event :: proc "c" (e: ^sapp.Event) {
    context = runtime.default_context()

    key_down := e.type == .KEY_DOWN 
    if key_down || e.type == .KEY_UP {
        #partial switch e.key_code {
        case .RIGHT: input.right = key_down
        case .LEFT:  input.left = key_down
        case .DOWN:  input.down = key_down
        case .UP:  input.up = key_down
        }
    }
}

frame :: proc "c" () {
    context = runtime.default_context()


    state.ticker += sapp.frame_duration()
    if (state.ticker * 1000 ) > GAME_TICK_MS {
        state.ticker = 0
        game_update()
    }
    game_draw()
    render()
}

cleanup :: proc "c" () {
    context = runtime.default_context()

    sg.shutdown()
}

main :: proc() {
    sapp.run({
        init_cb = init,
        frame_cb = frame,
        event_cb = event,
        cleanup_cb = cleanup,
        logger = { func = slog.func },

        width = VIEWPORT_WIDTH,
        height = VIEWPORT_HEIGHT,
        window_title = "Tetris",
        icon = { sokol_default = true },
        enable_clipboard = false,
        enable_dragndrop = false,
    })
}

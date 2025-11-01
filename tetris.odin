package main

import "core:math/rand"

import sdl "vendor:sdl3"
import sdl_img "vendor:sdl3/image"

GAME_FPS :: 23
GAME_TICKS_PER_FRAME :: 1000 / GAME_FPS
DOWN_INPUT_MAX_MS :: GAME_TICKS_PER_FRAME * 10

QUAD_SIZE :: 42
GRID_WIDTH :: 12
GRID_HEIGHT :: 18

SPRITE_SIZE :: 16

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

GridCheckResult :: enum {
    NONE, BORDER, BOTTOM, OTHER_PIECE
}

Quad :: struct #packed {
    pos: Vec2,
    color: Vec3,
}


GridQuad :: struct {
    color: Vec3,
    active: bool,
}

dirs : [4]Direction = { .NORTH, .EAST, .SOUTH, .WEST }

colors : [5]Vec3 = {
    { 1.0, 0.1, 0.1 }, // RED
    { 0.1, 1.0, 0.1 }, // GREEN
    { 0.5, 0.1, 1.0 }, // PURPLE
    { 0.1, 1.0, 1.0 }, // CYAN
    { 1.0, 0.8, 0.1 }, // ORANGE
}

pieces : [Piece][8]u8 = {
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
    win: ^sdl.Window,
    ren: ^sdl.Renderer,
    tex_atlas: ^sdl.Texture,
    quit: bool,
}

game : struct {
    piece: Piece,
    position: Ivec2,
    color: Vec3,
    dir: int,

    down_timer: u64,
    just_spawned: bool,

    grid: [GRID_HEIGHT][GRID_WIDTH]GridQuad
}

spawn_piece :: proc () {
    game.piece = rand.choice_enum(Piece)
    game.color = rand.choice(colors[:])
    game.position = { GRID_WIDTH / 2,  0 }
    game.dir = 0
    game.just_spawned = true
}

restart :: proc () {
    game.down_timer = sdl.GetTicks()

    for y := 0; y < GRID_HEIGHT; y += 1 {
        for x := 0; x < GRID_WIDTH; x += 1 {
            game.grid[y][x].active = false
        }
    }

    spawn_piece()
}

game_update :: proc () {
    pos := game.position
    dir := game.dir

    // Inputs
    if input.up {
        dir += 1
        if dir >= len(dirs) {
            dir = 0
        }
    } else if input.down {
        pos.y += 1
        game.down_timer = sdl.GetTicks() // reset down timer
    } else if input.left {
        pos.x += -1
    } else if input.right {
        pos.x += 1
    }

    if (sdl.GetTicks() - game.down_timer) > DOWN_INPUT_MAX_MS {
        game.down_timer = sdl.GetTicks()
        pos.y += 1
    }

    p := rotated_piece(game.piece, dirs[dir])

    result := grid_collide_check(pos, p)
    if result == .NONE {
        game.position = pos
        game.dir = dir
        game.just_spawned = false
    } else if result == .OTHER_PIECE || result == .BOTTOM {
        if game.just_spawned {
            restart()
        } else {

            // Confirm piece on the grid
            confirm_piece(game.position, game.dir, game.color)

            // Remove full lines
            rm_full_lines()

            // Next piece
            spawn_piece()
        }
    }
}

grid_collide_check :: proc (pos: Ivec2, piece: [4]Ivec2) -> GridCheckResult {
    for vec in piece {
        quad_pos := pos + vec

        if quad_pos.x > (GRID_WIDTH - 1) {
            return .BORDER
        } else if quad_pos.x < 0 {
            return .BORDER
        } else if quad_pos.y < 0 {
            return .BORDER
        } else if quad_pos.y > (GRID_HEIGHT - 1) {
            return .BOTTOM
        }

        if game.grid[quad_pos.y][quad_pos.x].active {
            return .OTHER_PIECE
        }
    }
    return .NONE
}

draw_quad :: proc(pos: Ivec2, color: Vec3) {
    dst := sdl.FRect{
        f32(pos.x) * QUAD_SIZE, f32(pos.y) * QUAD_SIZE, 
        QUAD_SIZE, QUAD_SIZE
    }
    sdl.SetTextureColorModFloat(state.tex_atlas, color.r, color.g, color.b)
    sdl.RenderTexture(state.ren, state.tex_atlas, nil, &dst)
}

game_draw :: proc () {
    // Draw piece
    for vec in rotated_piece(game.piece, dirs[game.dir]) {
        draw_quad(game.position + vec, game.color)
    }

    // Draw grid
    for y := 0; y < GRID_HEIGHT; y += 1 {
        for x := 0; x < GRID_WIDTH; x += 1 {
            quad := game.grid[y][x]

            if quad.active {
                draw_quad(Ivec2{ x, y }, quad.color)
            }
        }
    }
}

rotated_piece :: proc (p: Piece, dir: Direction) -> [4]Ivec2 {
    pattern := pieces[game.piece]

    result : [4]Ivec2
    idx := 0

    for i := 0; i < 8; i += 1 {
        p := pattern[i]

        if p == 'x' {
            result[idx] = get_rotated_coord(i, dir) 
            idx += 1
        }
    }

    return result
}

get_rotated_coord :: proc (i: int, dir: Direction) -> Ivec2 {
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

confirm_piece :: proc (position: Ivec2, direction: int, color: Vec3) {
    for vec in rotated_piece(game.piece, dirs[direction]) {
        pos := position + vec

        game.grid[pos.y][pos.x].color = color
        game.grid[pos.y][pos.x].active = true
    }
}

rm_full_lines :: proc () {
    for y := 0; y < GRID_HEIGHT; y += 1 {

        complete := true
        for x := 0; x < GRID_WIDTH; x += 1 {
            if !game.grid[y][x].active {
                complete = false
                break
            }
        }

        if complete { // if a line is complete
            for line := y; line > 0; line -= 1 {
                for lineX := 0; lineX < GRID_WIDTH; lineX += 1 {

                    up_value := game.grid[line-1][lineX]
                    game.grid[line][lineX] = up_value
                }
            }

            y += 1 // for neighbor lines
        }
    }
}

game_input :: proc () {
    e: sdl.Event
    for sdl.PollEvent(&e) {
        if e.type == .QUIT {
            state.quit = true
        }

        key_down := e.type == .KEY_DOWN 
        if key_down || e.type == .KEY_UP {
            #partial switch e.key.scancode {
            case .RIGHT: input.right = key_down
            case .LEFT:  input.left = key_down
            case .DOWN:  input.down = key_down
            case .UP:  input.up = key_down
            }
        }
    }
}

main :: proc() {
    ok := sdl.Init(sdl.INIT_VIDEO)
    if !ok {
        panic("Can't init SDL3 Video Module")
    }
    defer sdl.Quit()

    state.win = sdl.CreateWindow("Tetris", VIEWPORT_WIDTH, VIEWPORT_HEIGHT, nil)
    if state.win == nil {
        panic("Can't init SDL window")
    }
    defer sdl.DestroyWindow(state.win)

    state.ren = sdl.CreateRenderer(state.win, nil)
    if state.ren == nil {
        panic("Can't init SDL renderer")
    }
    defer sdl.DestroyRenderer(state.ren)

    
    surface := sdl_img.Load("assets/atlas.png")
    if surface == nil {
        panic("Can't load texture: atlas.png")
    }
    state.tex_atlas = sdl.CreateTextureFromSurface(state.ren, surface)
    sdl.SetTextureScaleMode(state.tex_atlas, .NEAREST)
    sdl.DestroySurface(surface)
    defer sdl.DestroyTexture(state.tex_atlas)

    restart()

    for !state.quit {
        startFrameTicks := sdl.GetTicks()

        game_input()

        game_update()

        sdl.SetRenderDrawColor(state.ren, 50, 50, 50, 255)
        sdl.RenderClear(state.ren)

        game_draw()

        sdl.RenderPresent(state.ren)

        currentFrameTicks := sdl.GetTicks() - startFrameTicks
        if currentFrameTicks < GAME_TICKS_PER_FRAME {
            sdl.Delay(u32(GAME_TICKS_PER_FRAME - currentFrameTicks))
        }
    }
}

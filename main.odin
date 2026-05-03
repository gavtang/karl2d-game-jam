package jumpy_game

import "core:fmt"
import "core:math"
import "core:math/rand"
import k2 "karl2d"

main :: proc() {
	init()
	for step() {}
	shutdown()
}

camera: k2.Camera

jumper_spritesheet_tex: k2.Texture
// 0: squat
// 1: default
// 2 - 3: jump
// 4: legs 45
// 5: legs 90
jumper_frame: int
jumper_pos: k2.Vec2
jumper_vel: k2.Vec2
jumper_charge_time: f32


sun_spritesheet_tex: k2.Texture
moon_spritesheet_tex: k2.Texture
trees_tex: k2.Texture
mountains_tex: k2.Texture

mute_spritesheet_tex: k2.Texture
// 0 - 1 : sun and moon variations

score: int
high_score: int
game_over: bool

JUMPER_FRAME_WIDTH :: 16.0
JUMPER_FRAME_HEIGHT :: 16.0

JUMPER_COLOR :: k2.Color{247, 232, 180, 255}

Jumper_State :: enum {
	Standing,
	Charging,
	Jumping,
}

jumper_state: Jumper_State

DEFAULT_GROUND_LEVEL :: 5000.0
ground_level: f32

time_in_air: f32
jump_height: f32


platforms_buffer: [500]k2.Rect

ab_jump: k2.Audio_Buffer
ab_land: k2.Audio_Buffer


music_stream: k2.Audio_Stream
MUSIC_TIME :: 125.0
music_stream2: k2.Audio_Stream
MUSIC2_TIME :: 150.0
music_version_playing: int

music_playing_clock: f32

sound_effects: bool
music_on: bool

init :: proc() {
	k2.init(1280, 720, "Jump!")
	jumper_spritesheet_tex = k2.load_texture_from_bytes(#load("art/jumper.png"))
	sun_spritesheet_tex = k2.load_texture_from_bytes(#load("art/sun.png"))
	moon_spritesheet_tex = k2.load_texture_from_bytes(#load("art/moon.png"))
	trees_tex = k2.load_texture_from_bytes(#load("art/trees.png"))
	mountains_tex = k2.load_texture_from_bytes(#load("art/mountains.png"))
	mute_spritesheet_tex = k2.load_texture_from_bytes(#load("art/mute_icons.png"))


	ab_jump = k2.load_audio_buffer_from_bytes(#load("jump.wav"))
	ab_land = k2.load_audio_buffer_from_bytes(#load("land.wav"))

	music_stream = k2.load_audio_stream_from_bytes(#load("music.ogg"))
	music_stream2 = k2.load_audio_stream_from_bytes(#load("music2.ogg"))

	k2.play_audio_stream(music_stream)
	music_version_playing = 0
	music_playing_clock = 0

	sound_effects = true
	music_on = true


	camera.zoom = 1
	camera.offset = k2.get_screen_size() / 2

	high_score = 0

	reset()
}

// Runs on init or on resetting the game
reset :: proc() {
	game_over = false
	jumper_frame = 1
	jumper_pos = {0.0, 100.0}
	jumper_vel = {0.0, 0.0}
	jumper_state = .Jumping

	ground_level = DEFAULT_GROUND_LEVEL
	time_in_air = 0
	if score > high_score {
		high_score = score
	}
	score = 0

	// Initialize platforms
	platforms_buffer[0] = {-50.0, 200.0, 100.0, 25}
	for i in 1 ..< len(platforms_buffer) {
		platforms_buffer[i] = generate_next_platform(platforms_buffer[i - 1])
	}
}

GAME_OVER_FLOOR :: 500.0

step :: proc() -> bool {
	if !k2.update() {
		return false
	}

	if music_on {
		switch music_version_playing {
		case 0:
			k2.update_audio_stream(music_stream)
			if music_playing_clock > MUSIC_TIME {
				k2.stop_audio_stream(music_stream)
				k2.play_audio_stream(music_stream2)
				music_version_playing = 1
				music_playing_clock = 0
			} else {

				music_playing_clock += k2.get_frame_time()
			}
		case 1:
			k2.update_audio_stream(music_stream2)
			if music_playing_clock > MUSIC2_TIME {
				k2.stop_audio_stream(music_stream2)
				k2.play_audio_stream(music_stream)
				music_version_playing = 0
				music_playing_clock = 0
			} else {

				music_playing_clock += k2.get_frame_time()
			}
		}

	}


	if jumper_pos.y >= GAME_OVER_FLOOR {
		game_over = true
	}
	// Update World
	process_player_input()
	if !game_over {
		check_ground()
		update_movement()
	}

	// update camera
	screen_size := k2.get_screen_size()
	camera.target = k2.Vec2{jumper_pos.x + (screen_size.x / 6.0), 0.0}


	k2.clear(sky_color())
	// Draw Background
	if is_daytime() {
		draw_sun()
	} else {
		draw_moon()
	}
	draw_parallax()
	// Draw World
	k2.set_camera(camera)

	update_sprite_frame()

	draw_jumper()
	draw_platforms()

	// Draw UI
	k2.set_camera(nil)
	if !sound_effects {
		k2.draw_texture_fit(mute_spritesheet_tex, k2.Rect{0, 0, 32, 32}, {50, 100, 32, 32})
	}
	if !music_on {
		k2.draw_texture_fit(mute_spritesheet_tex, k2.Rect{32, 0, 32, 32}, {100, 100, 32, 32})
	}
	if game_over {
		k2.draw_rect_vec({0, 0}, screen_size, k2.Color{0, 0, 0, 100})

		game_over_text := "GAME OVER"
		score_text := fmt.tprintf("Score: %d", score)
		high_score_text := fmt.tprintf("High Score: %d", high_score)
		new_high_score_text := fmt.tprintf("New High Score! %d", score)

		reset_text := "Press 'R' to restart"

		k2.draw_text(
			game_over_text,
			(screen_size / 2) - k2.measure_text(game_over_text, 75) / 2 - {0.0, 100.0},
			75,
			k2.RL_RAYWHITE,
		)
		if score > high_score {
			k2.draw_text(
				new_high_score_text,
				(screen_size / 2) - k2.measure_text(new_high_score_text, 45) / 2 - {0.0, 50.0},
				45,
				k2.RL_RAYWHITE,
			)

		} else {
			k2.draw_text(
				score_text,
				(screen_size / 2) - k2.measure_text(score_text, 45) / 2 - {0.0, 50.0},
				45,
				k2.RL_RAYWHITE,
			)
			k2.draw_text(
				high_score_text,
				(screen_size / 2) - k2.measure_text(high_score_text, 45) / 2 - {0.0, 0.0},
				45,
				k2.RL_RAYWHITE,
			)

		}
		k2.draw_text(
			reset_text,
			(screen_size / 2) - k2.measure_text(reset_text, 55) / 2 - {0.0, -65.0},
			55,
			k2.RL_RAYWHITE,
		)
	} else {
		score_text := fmt.tprintf("Score: %d", score)
		k2.draw_text(score_text, {50, 50}, 50, invert_color(contrast_color(sky_color())))
	}

	k2.present()

	free_all(context.temp_allocator)

	return true
}

shutdown :: proc() {
	k2.destroy_texture(jumper_spritesheet_tex)
	k2.destroy_texture(sun_spritesheet_tex)
	k2.destroy_texture(moon_spritesheet_tex)
	k2.destroy_texture(trees_tex)
	k2.destroy_texture(mountains_tex)
	k2.destroy_texture(mute_spritesheet_tex)

	k2.destroy_audio_buffer(ab_jump)
	k2.destroy_audio_buffer(ab_land)

	k2.destroy_audio_stream(music_stream)
	k2.destroy_audio_stream(music_stream2)

	k2.shutdown()
}

// Jumper params
JUMPER_SIZE :: k2.Vec2{100.0, 100.0}
ARROW_SCALE :: 0.3
ARROW_THICK_SCALE :: 1.0
ARROW_THICK_BASE :: 3.0
TRIANGLE_SCALE :: 2.0


draw_jumper :: proc() {
	src := k2.Rect {
		JUMPER_FRAME_WIDTH * f32(jumper_frame),
		0.0,
		JUMPER_FRAME_WIDTH,
		JUMPER_FRAME_HEIGHT,
	}
	dst := k2.Rect{jumper_pos.x - 50, jumper_pos.y - 100, JUMPER_SIZE.x, JUMPER_SIZE.y}
	k2.draw_texture_fit(jumper_spritesheet_tex, src, dst, {}, 0, JUMPER_COLOR)

	if jumper_state == .Charging {
		// draw charger arrow
		start := jumper_pos + k2.Vec2{JUMPER_SIZE.x / 2.75, -JUMPER_SIZE.y / 2}
		target := start + BASE_JUMP_VECTOR * charge_level() * ARROW_SCALE
		k2.draw_line(start, target, ARROW_THICK_BASE + ARROW_THICK_SCALE * charge_level(), k2.RED)
		tn := ARROW_THICK_BASE + ARROW_THICK_SCALE * TRIANGLE_SCALE * charge_level()
		t1 := target + k2.Vec2{tn, tn}
		t2 := target + k2.Vec2{-tn, -tn}
		t3 := target + k2.Vec2{tn, -tn}
		points := [3]k2.Vec2{t1, t2, t3}
		k2.draw_triangle(points, k2.RED)
	}

}


CHARGE_LOW :: 0.5
CHARGE_HIGH :: 3.0
charge_level :: proc() -> f32 {
	return min(jumper_charge_time, CHARGE_HIGH) + CHARGE_LOW
}

BASE_JUMP_VECTOR :: k2.Vec2{150, -250}
process_player_input :: proc() {
	dt := k2.get_frame_time()

	switch jumper_state {
	case .Standing:
		if k2.key_went_down(.Space) || k2.mouse_button_went_down(.Left) {
			jumper_state = .Charging
		}
	case .Charging:
		if k2.key_went_up(.Space) || k2.mouse_button_went_up(.Left) {
			jumper_state = .Jumping
			jumper_vel = BASE_JUMP_VECTOR * charge_level()
			// play jump sound
			jump_sound := k2.create_sound_from_audio_buffer(ab_jump)
			// k2.set_sound_pitch(jump_sound, rand.float32_range(0.8, 1.2))
			k2.set_sound_pitch(jump_sound, 0.3 + charge_level() * 0.25)

			// k2.set_sound_volume(jump_sound, rand.float32_range(0.7, 0.9))
			k2.set_sound_volume(jump_sound, 0.3 + charge_level() * 0.15)

			if sound_effects {
				k2.play_sound(jump_sound)
			}
			jumper_charge_time = 0 // reset

		} else {
			// charge up
			jumper_charge_time += dt
		}
	case .Jumping:
	// player has no input
	}

	if k2.key_went_up(.R) {
		reset()
	}

	if k2.key_went_down(.P) {
		music_on = !music_on
		if music_on {
			music_playing_clock = 0
			music_version_playing = 0
			k2.play_audio_stream(music_stream)
		} else {
			music_playing_clock = 0
			music_version_playing = 0
			k2.stop_audio_stream(music_stream)
			k2.stop_audio_stream(music_stream2)
		}
	}
	if k2.key_went_down(.M) {
		sound_effects = !sound_effects
	}

}

// GRAVITY :: 300.0
GRAVITY :: 500.0
SCORE_MULT :: 0.03

update_movement :: proc() {
	dt := k2.get_frame_time()
	// Gravity
	if jumper_pos.y < ground_level {
		jumper_vel.y += GRAVITY * dt
		time_in_air += dt
	} else if jumper_state == .Jumping && jumper_vel.y >= 0 {
		jumper_state = .Standing
		jumper_vel = {0.0, 0.0}
		time_in_air = 0

		score = int(jumper_pos.x * SCORE_MULT)

		update_platform_positions()

		// play landing sound
		land_sound := k2.create_sound_from_audio_buffer(ab_land)
		k2.set_sound_pitch(land_sound, rand.float32_range(0.8, 1.2))

		k2.set_sound_volume(land_sound, rand.float32_range(0.7, 0.9))

		if sound_effects {
			k2.play_sound(land_sound)
		}


	}

	jumper_pos += jumper_vel * dt
	// prevent going through the ground
	jumper_pos.y = min(jumper_pos.y, ground_level) // postive Y is down
}

update_sprite_frame :: proc() {
	switch jumper_state {
	case .Standing:
		jumper_frame = 1
	case .Charging:
		jumper_frame = 0
	case .Jumping:
		y := ground_level - jumper_pos.y
		switch {
		case y < 10:
			jumper_frame = 2
		case y < 20:
			jumper_frame = 3
		case y < 30:
			jumper_frame = 3
		case y < 45:
			jumper_frame = 4
		case:
			jumper_frame = 5

		}
	}
}

GRACE_BUFFER :: 20.0

check_ground :: proc() {
	ground_level = DEFAULT_GROUND_LEVEL
	for p, i in platforms_buffer {
		if jumper_pos.y - GRACE_BUFFER <= p.y &&
		   jumper_pos.x + JUMPER_SIZE.x * 0.4 >= p.x &&
		   jumper_pos.x - JUMPER_SIZE.x * 0.4 <= p.x + p.w {
			ground_level = p.y
		}
	}
}


project_jump :: proc(s: k2.Vec2, v: k2.Vec2, t: f32) -> k2.Vec2 {
	return s + v * t + 0.5 * GRAVITY * math.pow_f32(t, 2.0)
}

MAX_DIFFICULTY_X :: 20000.0

generate_next_platform :: proc(last: k2.Rect) -> k2.Rect {
	next := last
	tip := k2.Vec2{last.x + last.w, last.y}
	clamp_dist := min(jumper_pos.x, MAX_DIFFICULTY_X)
	base_max_charge := f32(CHARGE_LOW + 0.15)
	scaled_max_charge := (CHARGE_HIGH - base_max_charge) * (clamp_dist / MAX_DIFFICULTY_X)
	target_charge :=
		rand.float32_range(CHARGE_LOW, base_max_charge + scaled_max_charge) * BASE_JUMP_VECTOR
	target_time := rand.float32_range(0.05, 1.3)
	proj := project_jump(tip, target_charge, target_time)
	next.x = proj.x + 25.0
	next.y = proj.y

	difficulty_size_penalty := clamp_dist / MAX_DIFFICULTY_X

	next.w = rand.float32_range(
		50.0 - 20 * difficulty_size_penalty,
		200.0 - 130 * difficulty_size_penalty,
	)


	if next.y <= 250 && next.y >= 10 {
		return next
	}
	return generate_next_platform(last) // just randomly generate until it's in the params (lazy)
}


draw_platforms :: proc() {
	for p in platforms_buffer {
		// k2.draw_rect(p, k2.DARK_GRAY)
		// k2.draw_rect(p, invert_color(contrast_color(sky_color())))
		k2.draw_rect(p, invert_color(sky_color()))
		// draw topper
		topper := k2.Rect{p.x, p.y, p.w, 3}
		k2.draw_rect(topper, k2.DARK_GRAY)
	}
}

// move the platforms that are behind the player up to the front
DESPAWN_DIST :: 2000
update_platform_positions :: proc() {
	for p, i in platforms_buffer {
		if p.x + p.w < jumper_pos.x - DESPAWN_DIST {
			if i == 0 {
				platforms_buffer[i] = generate_next_platform(
					platforms_buffer[len(platforms_buffer) - 1],
				)
			} else {
				platforms_buffer[i] = generate_next_platform(platforms_buffer[i - 1])
			}
		}
	}
}

// Draw sun and moon based on player position.
DAY_CYCLE_LENGTH :: 30000
day_cycle_val :: proc() -> f32 {
	return math.mod(jumper_pos.x, DAY_CYCLE_LENGTH) / DAY_CYCLE_LENGTH
}

is_daytime :: proc() -> bool {
	return math.mod(jumper_pos.x, DAY_CYCLE_LENGTH * 2) <= DAY_CYCLE_LENGTH
}

// Uses background layer - screen positions not world
SUN_FRAME_WIDTH :: 32
SUN_FRAME_HEIGHT :: 32
SUN_SIZE :: k2.Vec2{150, 150}
draw_sun :: proc() {
	sun_frame := int(k2.get_time()) % 2
	screen := k2.get_screen_size()
	apex := k2.Vec2{screen.x / 2, screen.y * 0.25}

	target_pos := apex

	// SUN TRAVEL PATH
	// SCREEN WIDTH + SUN SIZE -> -SUN SIZE
	total_x := screen.x + SUN_SIZE.x * 2
	target_pos.x = screen.x + SUN_SIZE.x - total_x * day_cycle_val()
	target_pos.y += (math.abs(0.5 - day_cycle_val())) * screen.y * 0.25

	src := k2.Rect{SUN_FRAME_WIDTH * f32(sun_frame), 0.0, SUN_FRAME_WIDTH, SUN_FRAME_HEIGHT}
	dst := k2.Rect {
		target_pos.x - SUN_SIZE.x / 2,
		target_pos.y - SUN_SIZE.y / 2,
		SUN_SIZE.x,
		SUN_SIZE.y,
	}
	k2.draw_texture_fit(sun_spritesheet_tex, src, dst)
}


MOON_FRAME_WIDTH :: 32
MOON_FRAME_HEIGHT :: 32
MOON_SIZE :: k2.Vec2{150, 150}
draw_moon :: proc() {

	moon_frame := int(k2.get_time()) % 2
	screen := k2.get_screen_size()
	apex := k2.Vec2{screen.x / 2, screen.y * 0.25}

	target_pos := apex

	// MOON TRAVEL PATH
	// SCREEN WIDTH + MOON SIZE -> -MOON SIZE
	total_x := screen.x + MOON_SIZE.x * 2
	target_pos.x = screen.x + MOON_SIZE.x - total_x * day_cycle_val()
	target_pos.y += (math.abs(0.5 - day_cycle_val())) * screen.y * 0.25

	src := k2.Rect{MOON_FRAME_WIDTH * f32(moon_frame), 0.0, MOON_FRAME_WIDTH, MOON_FRAME_HEIGHT}
	dst := k2.Rect {
		target_pos.x - MOON_SIZE.x / 2,
		target_pos.y - MOON_SIZE.y / 2,
		MOON_SIZE.x,
		MOON_SIZE.y,
	}
	k2.draw_texture_fit(moon_spritesheet_tex, src, dst)
}


DUSK :: k2.Color{20, 10, 45, 255}
SUNRISE :: k2.Color{220, 110, 40, 255}
SUNSHINE :: k2.Color{90, 190, 255, 255}
SUNSET :: k2.Color{200, 50, 80, 255}
MOONSHINE :: k2.Color{50, 60, 90, 255}
sky_color :: proc() -> k2.Color {
	if is_daytime() {
		p1: f32 = 0.2
		p2: f32 = 0.5
		p3: f32 = 0.75
		p4: f32 = 1.0
		switch {
		case day_cycle_val() < p1:
			n := day_cycle_val()
			return colors_between(DUSK, SUNRISE, n / p1)
		case day_cycle_val() < p2:
			n := day_cycle_val() - p1
			return colors_between(SUNRISE, SUNSHINE, n / (p2 - p1))
		case day_cycle_val() < p3:
			n := day_cycle_val() - p2
			return colors_between(SUNSHINE, SUNSET, n / (p3 - p2))
		case:
			n := day_cycle_val() - p3
			return colors_between(SUNSET, DUSK, n / (p4 - p3))
		}
	} else {
		p1: f32 = 0.5
		p2: f32 = 1.0
		switch {
		case day_cycle_val() < p1:
			n := day_cycle_val()
			return colors_between(DUSK, MOONSHINE, n / p1)
		case:
			n := day_cycle_val() - p1
			return colors_between(MOONSHINE, DUSK, n / (p2 - p1))
		}
	}


	return k2.BLACK
}


colors_between :: proc(c1: k2.Color, c2: k2.Color, n: f32) -> k2.Color {
	t := math.clamp(n, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)

	r := u8(math.lerp(f32(c1.r), f32(c2.r), t))
	g := u8(math.lerp(f32(c1.g), f32(c2.g), t))
	b := u8(math.lerp(f32(c1.b), f32(c2.b), t))
	a := u8(math.lerp(f32(c1.a), f32(c2.a), t))
	return k2.Color{r, g, b, a}
}

contrast_color :: proc(c: k2.Color) -> k2.Color {
	return k2.Color{c.b, c.r, c.g, c.a}
}
invert_color :: proc(c: k2.Color) -> k2.Color {
	return k2.Color{255 - c.r, 255 - c.g, 255 - c.b, c.a}
}


draw_parallax :: proc() {
	screen := k2.get_screen_size()
	// mountains
	{
		MOUNTAINS_MULT :: 5.0
		MOUNTAINS_SCROLL_SPEED :: 0.05
		src := k2.get_texture_rect(trees_tex)
		offset := math.mod(jumper_pos.x * MOUNTAINS_SCROLL_SPEED, src.w * MOUNTAINS_MULT)
		t: f32 = 0.0

		for t <= screen.x * 1.5 {
			dst := k2.Rect {
				0.0 - offset + t,
				screen.y - src.h * MOUNTAINS_MULT,
				src.w * MOUNTAINS_MULT,
				src.h * MOUNTAINS_MULT,
			}
			k2.draw_texture_fit(mountains_tex, src, dst, {}, 0, k2.GRAY)

			t += dst.w
		}
	}
	// far trees
	{
		TREES_MULT :: 1.5
		TREES_SCROLL_SPEED :: 0.15

		src := k2.get_texture_rect(trees_tex)
		offset := math.mod(jumper_pos.x * TREES_SCROLL_SPEED, src.w * TREES_MULT)
		t: f32 = 0.0

		for t <= screen.x * 1.5 {
			dst := k2.Rect {
				0.0 - offset + t,
				screen.y - src.h * TREES_MULT - 16,
				src.w * TREES_MULT,
				src.h * TREES_MULT,
			}
			k2.draw_texture_fit(trees_tex, src, dst, {}, 0, k2.DARK_GRAY)

			t += dst.w
		}
	}
	// trees
	{
		TREES_MULT :: 2.5
		TREES_SCROLL_SPEED :: 0.3
		src := k2.get_texture_rect(trees_tex)
		offset := math.mod(jumper_pos.x * TREES_SCROLL_SPEED, src.w * TREES_MULT)
		t: f32 = 0.0

		for t <= screen.x * 1.5 {
			dst := k2.Rect {
				0.0 - offset + t,
				screen.y - src.h * TREES_MULT,
				src.w * TREES_MULT,
				src.h * TREES_MULT,
			}
			k2.draw_texture_fit(trees_tex, src, dst)

			t += dst.w
		}
	}


}


package main
import "core:math"
import rl "vendor:raylib"

max_bounce_angle :: f32(math.PI / 3) // 60 degrees from vertical

nrows :: i32(10)
ncols :: i32(10)
gap_x :: i32(10)
gap_y :: i32(10)

bar_width :: i32(80)
bar_height :: i32(30)

pad_width :: i32(150)
pad_height :: i32(10)
pad_color :: rl.WHITE
pad_speed :: f32(1000)

ball_width :: i32(20)
ball_height :: i32(20)
ball_color :: rl.RED
launch :: f32(600)
start_lives :: i32(3)
score_per_bar :: i32(10)

max_particles :: 2048
burst_size :: 20

Particle :: struct {
	x, y: f32,
	vx, vy: f32,
	life: f32, // seconds left; <= 0 means slot is free
	max_life: f32,
	color: rl.Color,
}

Game :: struct {
	particles: [max_particles]Particle,
	bar_center_x: [nrows][ncols]f32,
	bar_center_y: [nrows][ncols]f32,
	bar_draw: [nrows][ncols]bool,
	bar_color: [nrows][ncols]rl.Color,
	pad_center_x: f32,
	pad_center_y: f32,
	pad_velocity_x: f32,
	ball_center_x: f32,
	ball_center_y: f32,
	ball_velocity_x: f32,
	ball_velocity_y: f32,
	score: i32,
	lives: i32,
}

spawn_burst :: proc(g: ^Game, x, y: f32, color: rl.Color) {
	spawned := 0
	for &p in g.particles {
		if p.life > 0 { continue }
		angle := f32(rl.GetRandomValue(0, 359)) * math.PI / 180
		speed := f32(rl.GetRandomValue(100, 300))
		life := f32(rl.GetRandomValue(40, 80)) / 100
		p = Particle{x, y, speed * math.cos(angle), speed * math.sin(angle), life, life, color}
		spawned += 1
		if spawned == burst_size { break }
	}
}

update_particles :: proc(g: ^Game, dt: f32) {
	for &p in g.particles {
		if p.life <= 0 { continue }
		p.life -= dt
		p.x += p.vx * dt
		p.y += p.vy * dt
	}
}

init_game :: proc(x_offset:f32, y_offset:f32, g: ^Game) {
	g^ = {} // clear all state, including velocities
	g.lives = start_lives
	g.pad_center_x = f32(rl.GetScreenWidth()/2)
	g.pad_center_y = f32(rl.GetScreenHeight() - 50)
	g.ball_center_x = g.pad_center_x
	g.ball_center_y = g.pad_center_y - f32(pad_height + ball_height)/2 // sitting on the pad
	for r := i32(0); r < nrows; r += 1 {
		for c := i32(0); c < ncols; c += 1 {
			g.bar_center_x[r][c] = x_offset + f32((bar_width + gap_x) * c)
			g.bar_center_y[r][c] = y_offset + f32((bar_height + gap_y) * r)
			t := f32(r) / f32(nrows - 1)
			g.bar_color[r][c] = rl.ColorFromHSV(f32(240) * t, 1.0, 1.0)
			g.bar_draw[r][c] = true
		}
	}
}

draw :: proc(g: ^Game) {
	rl.DrawText(rl.TextFormat("SCORE: %d", g.score), 20, 5, 40, rl.WHITE)
	rl.DrawText(rl.TextFormat("LIVES: %d", g.lives), rl.GetScreenWidth() - 200, 5, 40, rl.WHITE)
	for p in g.particles {
		if p.life <= 0 { continue }
		rl.DrawRectangle(i32(p.x) - 2, i32(p.y) - 2, 4, 4, rl.Fade(p.color, p.life / p.max_life))
	}
	rl.DrawRectangle(i32(g.pad_center_x) - pad_width/2, i32(g.pad_center_y) - pad_height/2, pad_width, pad_height, pad_color)
	rl.DrawRectangle(i32(g.ball_center_x) - ball_width/2, i32(g.ball_center_y) - ball_height/2, ball_width, ball_height, ball_color)
	for r := i32(0); r < nrows; r += 1 {
		for c := i32(0); c < ncols; c += 1 {
			if (g.bar_draw[r][c]) {
				rl.DrawRectangle(i32(g.bar_center_x[r][c]) - bar_width/2, i32(g.bar_center_y[r][c]) - bar_height/2, bar_width, bar_height, g.bar_color[r][c])
			}
		}
	}
}

collision :: proc(g: ^Game) {
	// Ball-bar collision
	outer: for r := i32(0); r < nrows; r += 1{
		for c := i32(0); c < ncols; c += 1{
			cx := g.bar_center_x[r][c]
			cy := g.bar_center_y[r][c]
			if g.bar_draw[r][c] {
				if (abs(cx - g.ball_center_x) < f32(bar_width + ball_width)/2) && (abs(cy - g.ball_center_y) < f32(bar_height + ball_height)/2) {
					g.ball_velocity_y = -g.ball_velocity_y
					g.bar_draw[r][c] = false
					g.score += score_per_bar
					spawn_burst(g, g.ball_center_x, g.ball_center_y, g.bar_color[r][c])
					break outer
				}
			}
		}
	}

	// Ball-pad collision
	cx := g.pad_center_x
	cy := g.pad_center_y
	if (abs(cx - g.ball_center_x) < f32(pad_width + ball_width)/2)  && (abs(cy - g.ball_center_y) < f32(pad_height + ball_height)/2 && g.ball_velocity_y > 0) {
		// Hit position on pad: -1 (left edge) .. 0 (center) .. 1 (right edge)
		offset := clamp((g.ball_center_x - cx) / (f32(pad_width + ball_width)/2), -1, 1)
		angle := offset * max_bounce_angle
		speed := math.sqrt(g.ball_velocity_x*g.ball_velocity_x + g.ball_velocity_y*g.ball_velocity_y)
		g.ball_velocity_x = speed * math.sin(angle)
		g.ball_velocity_y = -speed * math.cos(angle)
		spawn_burst(g, g.ball_center_x, g.ball_center_y, pad_color)
	}

	// Ball-bounds collision
	if (g.ball_center_x <= f32(ball_width)/2 || g.ball_center_x >= f32(rl.GetScreenWidth()) - f32(ball_width)/2) {
		g.ball_velocity_x = -g.ball_velocity_x
	}
	if (g.ball_center_y <= f32(ball_height)/2) {
		g.ball_velocity_y = -g.ball_velocity_y
	}
}

main :: proc() {
	rl.SetConfigFlags({.WINDOW_RESIZABLE})
	rl.InitWindow(1920, 1080, "Breakout")
	rl.SetExitKey(.Q) // must come after InitWindow, which resets the exit key to ESC
	defer rl.CloseWindow()
	rl.MaximizeWindow()

	g: Game
	x_offset := f32(rl.GetScreenWidth()/2) - f32((bar_width + gap_x) * (ncols - 1))/2
	y_offset := f32(50)
	game_over := false
	init_game(x_offset, y_offset, &g)
	rl.SetTargetFPS(120)
	start_game := false
	pause := false
	for (!rl.WindowShouldClose()) {
		g.pad_velocity_x = 0
		if rl.IsKeyDown(.LEFT)  { g.pad_velocity_x -= pad_speed }
		if rl.IsKeyDown(.RIGHT) { g.pad_velocity_x += pad_speed }

		if start_game { collision(&g) }
		dt := rl.GetFrameTime()
		if rl.IsKeyPressed(.ESCAPE) { pause = !pause }
		if !start_game && !pause && !game_over && rl.IsKeyPressed(.SPACE) {
			start_game = true
			g.ball_velocity_y = -launch
		}
		if pause { dt = 0.0 }
		g.ball_center_x = g.ball_center_x + f32(g.ball_velocity_x * dt)
		g.ball_center_y = g.ball_center_y + f32(g.ball_velocity_y * dt)
		g.ball_center_x = clamp(g.ball_center_x, f32(ball_width)/2, f32(rl.GetScreenWidth()) - f32(ball_width)/2)
		g.ball_center_y = clamp(g.ball_center_y, f32(ball_height)/2, f32(rl.GetScreenHeight()) - f32(ball_height)/2)

		update_particles(&g, dt)

		g.pad_center_x = g.pad_center_x + f32(g.pad_velocity_x * dt)
		g.pad_center_x = clamp(g.pad_center_x, f32(pad_width)/2, f32(rl.GetScreenWidth()) - f32(pad_width)/2)

		if !start_game {
			g.ball_center_x = g.pad_center_x
			g.ball_center_y = g.pad_center_y - f32(pad_height + ball_height)/2
		}

		if !game_over && g.ball_center_y > g.pad_center_y + f32(pad_height)/2 {
			g.lives -= 1
			if g.lives <= 0 {
				game_over = true
			} else {
				start_game = false // ball goes back on the pad, wait for SPACE
				g.ball_velocity_x = 0
				g.ball_velocity_y = 0
			}
		}

		rl.BeginDrawing()
		defer rl.EndDrawing()
		rl.ClearBackground(rl.BLACK)
		if !game_over {
			draw(&g)
			if !start_game {
				rl.DrawText("Press SPACE to launch", rl.GetScreenWidth()/2 - 200, rl.GetScreenHeight()/2, 40, rl.WHITE)
			}
		} else {
			rl.DrawText("Game Over! Press 'R' to Try Again", rl.GetScreenWidth()/2 - 500, rl.GetScreenHeight()/2 - 200, 60, rl.WHITE)
			rl.DrawText(rl.TextFormat("Final Score: %d", g.score), rl.GetScreenWidth()/2 - 200, rl.GetScreenHeight()/2 - 100, 50, rl.WHITE)
			if rl.IsKeyPressed(.R) {
				init_game(x_offset, y_offset, &g)
				game_over = false
				start_game = false
			}
		}
	}
}

module Starfall
  WIDTH = 960
  HEIGHT = 600
  SHIP_SPEED = 360.0
  COLORS = [Raylib::SKYBLUE, Raylib::VIOLET, Raylib::ORANGE, Raylib::PINK].freeze
end

Selenite::Game.run(title: "Starfall", width: Starfall::WIDTH, height: Starfall::HEIGHT,
                   audio: false, background: Raylib::BLACK) do |game|
  records = game.storage(path: File.join(__dir__, "game-data", "starfall"),
                         partition_size: 8).table("records")
  records.insert(best_score: 0, best_wave: 1) unless records[0]
  record = records[0]
  best_score = record["best_score"]
  best_wave = record["best_wave"]
  ship = { x: 480.0, y: 530.0, lives: 3, shield: 0.0, rapid: 0.0, cooldown: 0.0 }
  bullets = []
  enemies = []
  enemy_bullets = []
  pickups = []
  particles = []
  score = 0
  wave = 1
  wave_delay = 0.0
  mode = :title
  paused = false
  background_stars = Array.new(80) { [Random.rand(0..Starfall::WIDTH), Random.rand(0..Starfall::HEIGHT), Random.rand(1..3)] }

  spawn_wave = lambda do
    count = [4 + wave, 15].min
    enemies = Array.new(count) do |index|
      { x: 90.0 + index * 780.0 / [count - 1, 1].max, y: -40.0 - (index % 3) * 55,
        speed: 50.0 + wave * 6, phase: index * 0.7, hp: wave > 4 && index.zero? ? 4 : 1,
        radius: wave > 4 && index.zero? ? 25 : 14, fire: Random.rand(0.7..2.2) }
    end
    wave_delay = 0.0
  end

  start_run = lambda do
    ship = { x: 480.0, y: 530.0, lives: 3, shield: 1.0, rapid: 0.0, cooldown: 0.0 }
    bullets = []
    enemies = []
    enemy_bullets = []
    pickups = []
    particles = []
    score = 0
    wave = 1
    wave_delay = 0.0
    paused = false
    mode = :playing
    spawn_wave.call
  end

  game.update do |dt|
    frame = [dt, 0.05].min
    if mode == :title || mode == :game_over
      start_run.call if game.pressed?(Raylib::KEY_ENTER) || game.pressed?(Raylib::KEY_SPACE)
      next
    end
    paused = !paused if game.pressed?(Raylib::KEY_P)
    next if paused

    ship[:shield] = [ship[:shield] - frame, 0.0].max
    ship[:rapid] = [ship[:rapid] - frame, 0.0].max
    ship[:cooldown] = [ship[:cooldown] - frame, 0.0].max
    move = (game.key?(Raylib::KEY_D) || game.key?(Raylib::KEY_RIGHT) ? 1.0 : 0.0) -
           (game.key?(Raylib::KEY_A) || game.key?(Raylib::KEY_LEFT) ? 1.0 : 0.0)
    boost = game.key?(Raylib::KEY_LEFT_SHIFT) || game.key?(Raylib::KEY_RIGHT_SHIFT)
    ship[:x] = (ship[:x] + move * Starfall::SHIP_SPEED * (boost ? 1.5 : 1.0) * frame).clamp(28, Starfall::WIDTH - 28)
    if game.key?(Raylib::KEY_SPACE) && ship[:cooldown] <= 0
      bullets << { x: ship[:x] - 9, y: ship[:y] - 24, vy: -520.0 }
      bullets << { x: ship[:x] + 9, y: ship[:y] - 24, vy: -520.0 }
      ship[:cooldown] = ship[:rapid] > 0 ? 0.12 : 0.28
    end
    bullets.each { |bullet| bullet[:y] += bullet[:vy] * frame }
    bullets.reject! { |bullet| bullet[:y] < -20 }

    enemies.each do |enemy|
      enemy[:phase] += frame * (0.8 + wave * 0.03)
      enemy[:x] += Math.sin(enemy[:phase]) * 85.0 * frame
      enemy[:y] += enemy[:speed] * frame
      enemy[:fire] -= frame
      if enemy[:fire] <= 0 && enemy[:y] < Starfall::HEIGHT - 100
        enemy_bullets << { x: enemy[:x], y: enemy[:y] + enemy[:radius], vy: 210.0 + wave * 12 }
        enemy[:fire] = Random.rand(1.0..2.4) / [wave * 0.1, 1.0].max
      end
    end
    enemy_bullets.each { |bullet| bullet[:y] += bullet[:vy] * frame }
    enemy_bullets.reject! { |bullet| bullet[:y] > Starfall::HEIGHT + 20 }

    bullets.each do |bullet|
      enemy = enemies.find do |candidate|
        candidate[:hp] > 0 &&
          Math.hypot(candidate[:x] - bullet[:x], candidate[:y] - bullet[:y]) < candidate[:radius] + 5
      end
      next unless enemy
      bullet[:y] = -100
      enemy[:hp] -= 1
      if enemy[:hp] <= 0
        score += 100 + wave * 10
        if Random.rand < 0.18
          pickups << { x: enemy[:x], y: enemy[:y], kind: Random.rand < 0.5 ? :shield : :rapid }
        end
        6.times do |index|
          particles << { x: enemy[:x], y: enemy[:y], vx: Math.cos(index) * 70,
                         vy: Math.sin(index) * 70, life: 0.45 }
        end
      end
    end
    enemies.reject! { |enemy| enemy[:hp] <= 0 || enemy[:y] > Starfall::HEIGHT + 30 }

    pickups.each do |pickup|
      pickup[:y] += 115.0 * frame
      next if Math.hypot(ship[:x] - pickup[:x], ship[:y] - pickup[:y]) > 25
      if pickup[:kind] == :shield
        ship[:shield] = 5.0
      else
        ship[:rapid] = 7.0
      end
      pickup[:y] = Starfall::HEIGHT + 100
    end
    pickups.reject! { |pickup| pickup[:y] > Starfall::HEIGHT + 20 }

    particles.each do |particle|
      particle[:x] += particle[:vx] * frame
      particle[:y] += particle[:vy] * frame
      particle[:life] -= frame
    end
    particles.reject! { |particle| particle[:life] <= 0 }

    if ship[:shield] <= 0
      hit = enemy_bullets.any? do |bullet|
        Math.hypot(ship[:x] - bullet[:x], ship[:y] - bullet[:y]) < 22
      end || enemies.any? do |enemy|
        Math.hypot(ship[:x] - enemy[:x], ship[:y] - enemy[:y]) < enemy[:radius] + 16
      end
      if hit
        ship[:lives] -= 1
        ship[:shield] = 1.8
        enemy_bullets.clear
        if ship[:lives] <= 0
          mode = :game_over
          best_score = [best_score, score].max
          best_wave = [best_wave, wave].max
        end
      end
    end

    if enemies.empty?
      wave_delay += frame
      if wave_delay >= 1.2
        wave += 1
        spawn_wave.call
      end
    end
    background_stars.each do |star|
      star[1] = (star[1] + star[2] * 18 * frame) % Starfall::HEIGHT
    end
  end

  game.on_close do
    records.update(0) do |row|
      row["best_score"] = [row["best_score"], score].max
      row["best_wave"] = [row["best_wave"], wave].max
    end
    game.save
  end

  game.draw do
    background_stars.each do |x, y, size|
      Raylib.DrawCircle(x, y.to_i, size, Raylib.Fade(Raylib::SKYBLUE, 0.55))
    end
    enemies.each do |enemy|
      color = enemy[:hp] > 1 ? Raylib::ORANGE : Starfall::COLORS[wave % Starfall::COLORS.length]
      Raylib.DrawPoly(Raylib::Vector2.create(enemy[:x], enemy[:y]), 6, enemy[:radius], 30, color)
      Raylib.DrawCircle(enemy[:x].to_i - 5, enemy[:y].to_i - 2, 2, Raylib::WHITE)
      Raylib.DrawCircle(enemy[:x].to_i + 5, enemy[:y].to_i - 2, 2, Raylib::WHITE)
    end
    bullets.each { |bullet| Raylib.DrawRectangle(bullet[:x].to_i - 2, bullet[:y].to_i, 4, 14, Raylib::GOLD) }
    enemy_bullets.each { |bullet| Raylib.DrawCircle(bullet[:x].to_i, bullet[:y].to_i, 5, Raylib::RED) }
    pickups.each do |pickup|
      color = pickup[:kind] == :shield ? Raylib::LIME : Raylib::VIOLET
      Raylib.DrawCircle(pickup[:x].to_i, pickup[:y].to_i, 9, color)
      Raylib.DrawCircleLines(pickup[:x].to_i, pickup[:y].to_i, 11, Raylib::WHITE)
    end
    particles.each { |particle| Raylib.DrawCircle(particle[:x].to_i, particle[:y].to_i, 3, Raylib::Fade(Raylib::GOLD, particle[:life] / 0.45)) }
    ship_color = ship[:shield] > 0 ? Raylib::LIME : Raylib::SKYBLUE
    Raylib.DrawTriangle([ship[:x], ship[:y] - 20], [ship[:x] - 17, ship[:y] + 15],
                        [ship[:x] + 17, ship[:y] + 15], ship_color)
    Raylib.DrawCircleLines(ship[:x].to_i, ship[:y].to_i, ship[:shield] > 0 ? 26 : 20,
                           Raylib.Fade(ship_color, ship[:shield] > 0 ? 0.75 : 0.25))
  end

  game.draw_ui do
    game.rect(0, 0, game.width, 54, Raylib.Fade(Raylib::BLACK, 0.76))
    game.text("STARFALL   WAVE #{wave}", 16, 14, size: 22, color: Raylib::GOLD)
    game.text("Score #{score}   Best #{best_score}   Hulls #{ship[:lives]}",
              game.width * 0.72, 19, size: 19, color: Raylib::RAYWHITE, center: true)
    game.text("A/D or arrows move   Space fire   Shift boost   P pause",
              game.width / 2, game.height - 40, size: 16,
              color: Raylib::LIGHTGRAY, center: true)
    game.text("SHIELD" + (ship[:shield] > 0 ? " %.1fs" % ship[:shield] : "") +
              "   RAPID FIRE" + (ship[:rapid] > 0 ? " %.1fs" % ship[:rapid] : ""),
              game.width / 2, game.height - 20, size: 15,
              color: Raylib::SKYBLUE, center: true)

    overlay = if mode == :title
                ["STARFALL", "Survive the waves. Collect green shields and violet rapid-fire boosts.", "Press Enter or Space to launch"]
              elsif mode == :game_over
                ["SHIP LOST", "Score #{score}   Wave #{wave}   Best #{best_score}   Record wave #{best_wave}", "Press Enter to play again"]
              elsif paused
                ["PAUSED", "Your ship is safe while the action is paused.", "Press P to resume"]
              end
    if overlay
      game.rect(0, game.height / 2 - 80, game.width, 160, Raylib.Fade(Raylib::BLACK, 0.9))
      game.text(overlay[0], game.width / 2, game.height / 2 - 52,
                size: 34, color: Raylib::GOLD, center: true)
      game.text(overlay[1], game.width / 2, game.height / 2 - 2,
                size: 16, color: Raylib::RAYWHITE, center: true)
      game.text(overlay[2], game.width / 2, game.height / 2 + 38,
                size: 18, color: Raylib::SKYBLUE, center: true)
    end
  end
end

module CrystalCaverns
  PLAYER_WIDTH = 28
  PLAYER_HEIGHT = 38
  LEVELS = [
    {
      name: "Sunken Gallery", width: 1500, start: [64, 500],
      exit: [1400, 490, 48, 90],
      platforms: [[0, 560, 300, 160], [370, 490, 150, 24], [590, 420, 160, 24],
                  [830, 490, 150, 24], [1050, 420, 150, 24], [1260, 550, 240, 170]],
      crystals: [[150, 520], [420, 450], [650, 380], [900, 450], [1100, 380], [1330, 510]],
      enemies: [[460, 462, 390, 510], [900, 462, 850, 970], [1330, 522, 1270, 1460]]
    },
    {
      name: "Echo Bridge", width: 1700, start: [64, 490],
      exit: [1600, 490, 48, 90],
      platforms: [[0, 550, 230, 170], [300, 480, 130, 24], [510, 410, 140, 24],
                  [740, 340, 140, 24], [970, 420, 150, 24], [1210, 490, 130, 24],
                  [1440, 550, 260, 170]],
      crystals: [[120, 510], [340, 440], [550, 370], [780, 300], [1020, 380],
                 [1250, 450], [1510, 510]],
      enemies: [[340, 452, 300, 420], [800, 312, 740, 850], [1260, 462, 1210, 1330],
                [1510, 522, 1450, 1640]]
    },
    {
      name: "The Heart Chamber", width: 1800, start: [64, 490],
      exit: [1700, 490, 48, 90],
      platforms: [[0, 550, 250, 170], [330, 470, 140, 24], [560, 390, 140, 24],
                  [790, 310, 150, 24], [1030, 390, 140, 24], [1260, 470, 140, 24],
                  [1500, 550, 300, 170]],
      crystals: [[110, 510], [370, 430], [600, 350], [840, 270], [1070, 350],
                 [1300, 430], [1560, 510]],
      enemies: [[380, 442, 330, 460], [840, 282, 800, 910], [1310, 442, 1260, 1380],
                [1580, 522, 1510, 1760]]
    }
  ].freeze
end

Selenite::Game.run(title: "Crystal Caverns", width: 960, height: 600,
                   audio: false, background: Raylib::DARKBLUE) do |game|
  records = game.storage(path: File.join(__dir__, "game-data", "crystal-caverns"),
                         partition_size: 8).table("records")
  records.insert(best_score: 0, clears: 0) unless records[0]
  best_score = records[0]["best_score"]

  player = { x: 64.0, y: 500.0, vx: 0.0, vy: 0.0, grounded: false, invulnerable: 0.0 }
  level_index = 0
  score = 0
  lives = 3
  mode = :title
  paused = false
  crystals = []
  enemies = []
  camera = Raylib::Camera2D.create(target: Raylib::Vector2.create(0, 0))
  game.camera = camera

  load_level = lambda do
    level = CrystalCaverns::LEVELS[level_index]
    player[:x], player[:y] = level[:start].map(&:to_f)
    player[:vx] = player[:vy] = 0.0
    player[:grounded] = false
    crystals = level[:crystals].map { |x, y| { x: x.to_f, y: y.to_f, taken: false } }
    enemies = level[:enemies].map do |x, y, left, right|
      { x: x.to_f, y: y.to_f, left: left.to_f, right: right.to_f, direction: 1.0, alive: true }
    end
  end

  start_run = lambda do
    level_index = 0
    score = 0
    lives = 3
    paused = false
    load_level.call
    mode = :playing
  end

  overlapping = lambda do |ax, ay, aw, ah, bx, by, bw, bh|
    ax < bx + bw && ax + aw > bx && ay < by + bh && ay + ah > by
  end

  hit_player = lambda do
    if player[:invulnerable] <= 0
      lives -= 1
      player[:x], player[:y] = CrystalCaverns::LEVELS[level_index][:start].map(&:to_f)
      player[:vx] = player[:vy] = 0.0
      player[:invulnerable] = 1.3
      if lives <= 0
        mode = :game_over
        best_score = [best_score, score].max
      end
    end
  end

  load_level.call
  game.update do |dt|
    frame = [dt, 0.05].min
    if mode == :title || mode == :game_over || mode == :victory
      start_run.call if game.pressed?(Raylib::KEY_ENTER) || game.pressed?(Raylib::KEY_SPACE)
      next
    end
    paused = !paused if game.pressed?(Raylib::KEY_P)
    next if paused

    level = CrystalCaverns::LEVELS[level_index]
    player[:invulnerable] = [player[:invulnerable] - frame, 0.0].max
    direction = (game.key?(Raylib::KEY_D) || game.key?(Raylib::KEY_RIGHT) ? 1.0 : 0.0) -
                (game.key?(Raylib::KEY_A) || game.key?(Raylib::KEY_LEFT) ? 1.0 : 0.0)
    player[:vx] = direction * 250.0
    if player[:grounded] && (game.pressed?(Raylib::KEY_SPACE) ||
       game.pressed?(Raylib::KEY_W) || game.pressed?(Raylib::KEY_UP))
      player[:vy] = -510.0
      player[:grounded] = false
    end

    player[:x] += player[:vx] * frame
    CrystalCaverns::LEVELS[level_index][:platforms].each do |x, y, width, height|
      next unless overlapping.call(player[:x], player[:y], CrystalCaverns::PLAYER_WIDTH,
                                   CrystalCaverns::PLAYER_HEIGHT, x, y, width, height)
      player[:x] = player[:vx] >= 0 ? x - CrystalCaverns::PLAYER_WIDTH : x + width
    end
    player[:x] = player[:x].clamp(0, level[:width] - CrystalCaverns::PLAYER_WIDTH)

    previous_y = player[:y]
    player[:vy] = [player[:vy] + 1250.0 * frame, 900.0].min
    player[:y] += player[:vy] * frame
    player[:grounded] = false
    level[:platforms].each do |x, y, width, height|
      next unless overlapping.call(player[:x], player[:y], CrystalCaverns::PLAYER_WIDTH,
                                   CrystalCaverns::PLAYER_HEIGHT, x, y, width, height)
      if player[:vy] >= 0 && previous_y + CrystalCaverns::PLAYER_HEIGHT <= y + 8
        player[:y] = y - CrystalCaverns::PLAYER_HEIGHT
        player[:vy] = 0.0
        player[:grounded] = true
      elsif player[:vy] < 0 && previous_y >= y + height - 8
        player[:y] = y + height
        player[:vy] = 0.0
      end
    end

    crystals.each do |crystal|
      next if crystal[:taken]
      if overlapping.call(player[:x], player[:y], CrystalCaverns::PLAYER_WIDTH,
                          CrystalCaverns::PLAYER_HEIGHT, crystal[:x] - 12, crystal[:y] - 12, 24, 24)
        crystal[:taken] = true
        score += 100
      end
    end

    enemies.each do |enemy|
      next unless enemy[:alive]
      enemy[:x] += enemy[:direction] * 78.0 * frame
      enemy[:direction] *= -1 if enemy[:x] < enemy[:left] || enemy[:x] > enemy[:right]
      next unless overlapping.call(player[:x], player[:y], CrystalCaverns::PLAYER_WIDTH,
                                   CrystalCaverns::PLAYER_HEIGHT, enemy[:x] - 16, enemy[:y] - 20, 32, 32)
      if player[:vy] > 0 && previous_y + CrystalCaverns::PLAYER_HEIGHT <= enemy[:y] - 12
        enemy[:alive] = false
        player[:vy] = -350.0
        score += 200
      else
        hit_player.call
      end
    end

    hit_player.call if player[:y] > 760
    if overlapping.call(player[:x], player[:y], CrystalCaverns::PLAYER_WIDTH,
                        CrystalCaverns::PLAYER_HEIGHT, *level[:exit])
      if level_index == CrystalCaverns::LEVELS.length - 1
        mode = :victory
        best_score = [best_score, score].max
        records.update(0) { |row| row["clears"] += 1 }
        game.save
      else
        level_index += 1
        load_level.call
      end
    end
    game.camera.target = Raylib::Vector2.create(player[:x] + 14, player[:y] + 19)
    game.camera.offset = Raylib::Vector2.create(game.width / 2.0, game.height / 2.0)
  end

  game.on_close do
    records.update(0) { |row| row["best_score"] = [row["best_score"], score].max }
    game.save
  end

  game.draw do
    level = CrystalCaverns::LEVELS[level_index]
    level[:platforms].each do |x, y, width, height|
      Raylib.DrawRectangle(x, y, width, height, Raylib::BROWN)
      Raylib.DrawRectangle(x, y, width, 6, Raylib::GOLD)
    end
    crystals.each do |crystal|
      next if crystal[:taken]
      Raylib.DrawPoly(Raylib::Vector2.create(crystal[:x], crystal[:y]), 4, 12, 45, Raylib::SKYBLUE)
      Raylib.DrawCircleLines(crystal[:x].to_i, crystal[:y].to_i, 12, Raylib::WHITE)
    end
    enemies.each do |enemy|
      next unless enemy[:alive]
      Raylib.DrawRectangleRounded([enemy[:x] - 16, enemy[:y] - 20, 32, 32], 0.35, 6, Raylib::MAROON)
      Raylib.DrawCircle(enemy[:x].to_i - 6, enemy[:y].to_i - 8, 3, Raylib::YELLOW)
      Raylib.DrawCircle(enemy[:x].to_i + 6, enemy[:y].to_i - 8, 3, Raylib::YELLOW)
    end
    ex, ey, ew, eh = level[:exit]
    Raylib.DrawRectangleLinesEx([ex, ey, ew, eh], 4.0, Raylib::LIME)
    Raylib.DrawRectangleRounded([player[:x], player[:y], CrystalCaverns::PLAYER_WIDTH,
                                 CrystalCaverns::PLAYER_HEIGHT], 0.25, 5,
                                player[:invulnerable] > 0 ? Raylib::WHITE : Raylib::SKYBLUE)
  end

  game.draw_ui do
    game.rect(0, 0, game.width, 62, Raylib.Fade(Raylib::BLACK, 0.82))
    game.text("CRYSTAL CAVERNS", 16, 10, size: 23, color: Raylib::GOLD)
    game.text("Level #{level_index + 1}/#{CrystalCaverns::LEVELS.length}: #{CrystalCaverns::LEVELS[level_index][:name]}",
              16, 37, size: 15, color: Raylib::RAYWHITE)
    game.text("Score #{score}   Best #{best_score}   Lives #{lives}   Crystals left #{crystals.count { |gem| !gem[:taken] }}",
              game.width * 0.73, 22, size: 17, color: Raylib::SKYBLUE, center: true)
    game.text("A/D or arrows move   Space/W/Up jump   P pause   Esc quit",
              16, game.height - 25, size: 15, color: Raylib::RAYWHITE)

    overlay = case mode
              when :title then ["CRYSTAL CAVERNS", "Reach the green gate. Stomp cave sprites or avoid them.", "Press Enter to begin"]
              when :game_over then ["RUN OVER", "Your score: #{score}   Best: #{best_score}", "Press Enter to try again"]
              when :victory then ["CAVERNS CLEARED!", "Final score: #{score}   Best: #{best_score}", "Press Enter for another run"]
              else paused ? ["PAUSED", "Take a breather.", "Press P to resume"] : nil
              end
    if overlay
      game.rect(0, game.height / 2 - 88, game.width, 176, Raylib.Fade(Raylib::BLACK, 0.88))
      game.text(overlay[0], game.width / 2, game.height / 2 - 60,
                size: 30, color: Raylib::GOLD, center: true)
      game.text(overlay[1], game.width / 2, game.height / 2 - 12,
                size: 17, color: Raylib::RAYWHITE, center: true)
      game.text(overlay[2], game.width / 2, game.height / 2 + 34,
                size: 18, color: Raylib::SKYBLUE, center: true)
    end
  end
end

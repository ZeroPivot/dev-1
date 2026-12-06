module BubbleVault
  WIDTH = 960
  HEIGHT = 720
  RADIUS = 18.0
  DIAMETER = RADIUS * 2
  ROW_STEP = RADIUS * Math.sqrt(3)
  COLUMNS = 15
  MAX_ROWS = 16
  TOP = 82.0
  LEFT = 201.0
  WALL_LEFT = 178.0
  WALL_RIGHT = 782.0
  SHOOTER_X = WIDTH / 2.0
  SHOOTER_Y = HEIGHT - 72.0
  MAX_STAGES = 5
  COLORS = [Raylib::SKYBLUE, Raylib::GOLD, Raylib::LIME,
            Raylib::VIOLET, Raylib::PINK].freeze
  COLOR_NAMES = %w[CYAN GOLD LIME VIOLET PINK].freeze
end

Selenite::Game.run(title: "Bubble Vault", width: BubbleVault::WIDTH,
                   height: BubbleVault::HEIGHT, audio: false, background: Raylib::DARKBLUE) do |game|
  records = game.storage(path: File.join(__dir__, "game-data", "bubble-vault"),
                         partition_size: 8).table("records")
  records.insert(best_score: 0, best_stage: 1) unless records[0]
  best_score = records[0]["best_score"]
  best_stage = records[0]["best_stage"]
  bubbles = {}
  current_color = 0
  next_color = 1
  projectile = nil
  aim_angle = 0.0
  stage = 1
  score = 0
  shots = 0
  shots_to_drop = 5
  mode = :title
  paused = false
  clear_timer = 0.0
  message = ""

  center_for = lambda do |row, col|
    [BubbleVault::LEFT + col * BubbleVault::DIAMETER + (row.odd? ? BubbleVault::RADIUS : 0),
     BubbleVault::TOP + row * BubbleVault::ROW_STEP]
  end

  neighbors = lambda do |row, col|
    offsets = row.odd? ? [[-1, 0], [1, 0], [0, -1], [1, -1], [0, 1], [1, 1]] :
                         [[-1, 0], [1, 0], [-1, -1], [0, -1], [-1, 1], [0, 1]]
    offsets.map { |dx, dy| [row + dy, col + dx] }
           .select { |r, c| r >= 0 && r < BubbleVault::MAX_ROWS && c >= 0 && c < BubbleVault::COLUMNS }
  end

  fill_board = lambda do
    bubbles = {}
    rows = [6 + (stage - 1) / 2, 9].min
    color_count = [3 + (stage - 1) / 2, BubbleVault::COLORS.length].min
    rows.times do |row|
      BubbleVault::COLUMNS.times do |col|
        color = (col + row * 2 + (row.odd? ? 1 : 0)) % color_count
        bubbles[[row, col]] = color
      end
    end
    current_color = Random.rand(color_count)
    next_color = Random.rand(color_count)
    projectile = nil
    shots = 0
  end

  start_game = lambda do
    stage = 1
    score = 0
    shots_to_drop = 5
    paused = false
    fill_board.call
    mode = :playing
  end

  record_score = lambda do
    best_score = [best_score, score].max
    best_stage = [best_stage, stage].max
    records.update(0) do |record|
      record["best_score"] = [record["best_score"], best_score].max
      record["best_stage"] = [record["best_stage"], best_stage].max
    end
    game.save
  end

  find_attachment = lambda do |x, y|
    candidates = []
    BubbleVault::MAX_ROWS.times do |row|
      BubbleVault::COLUMNS.times do |col|
        cell = [row, col]
        next if bubbles.key?(cell)
        next unless row.zero? || neighbors.call(row, col).any? { |neighbor| bubbles.key?(neighbor) }
        cx, cy = center_for.call(row, col)
        dx = cx - x
        dy = cy - y
        next if bubbles.any? do |(other_row, other_col), _color|
          ox, oy = center_for.call(other_row, other_col)
          Math.hypot(cx - ox, cy - oy) < BubbleVault::DIAMETER - 1
        end
        candidates << [dx * dx + dy * dy, row, col]
      end
    end
    closest = candidates.min_by(&:first)
    closest && [closest[1], closest[2]]
  end

  remove_matches = lambda do |origin|
    color = bubbles[origin]
    cluster = [origin]
    visited = { origin => true }
    index = 0
    while index < cluster.length
      row, col = cluster[index]
      neighbors.call(row, col).each do |neighbor|
        next if visited[neighbor] || bubbles[neighbor] != color
        visited[neighbor] = true
        cluster << neighbor
      end
      index += 1
    end
    next 0 if cluster.length < 3

    cluster.each { |cell| bubbles.delete(cell) }
    score += cluster.length * 10
    attached = {}
    queue = bubbles.keys.select { |row, _col| row.zero? }
    queue.each { |cell| attached[cell] = true }
    index = 0
    while index < queue.length
      row, col = queue[index]
      neighbors.call(row, col).each do |neighbor|
        next unless bubbles.key?(neighbor) && !attached[neighbor]
        attached[neighbor] = true
        queue << neighbor
      end
      index += 1
    end
    fallen = bubbles.keys.reject { |cell| attached[cell] }
    fallen.each { |cell| bubbles.delete(cell) }
    score += fallen.length * 20
    cluster.length + fallen.length
  end

  add_pressure_row = lambda do
    shifted = {}
    bubbles.each do |(row, col), color|
      shifted[[row + 1, col]] = color
    end
    bubbles = shifted
    color_count = [3 + (stage - 1) / 2, BubbleVault::COLORS.length].min
    BubbleVault::COLUMNS.times do |col|
      color = (col * 2 + stage + shots) % color_count
      bubbles[[0, col]] = color
    end
    too_low = bubbles.keys.any? do |row, _col|
      row >= BubbleVault::MAX_ROWS ||
        center_for.call(row, 0)[1] + BubbleVault::RADIUS >= BubbleVault::SHOOTER_Y - 70
    end
    if too_low
      mode = :game_over
      record_score.call
    end
  end

  fill_board.call
  game.update do |dt|
    frame = [dt, 0.05].min
    if mode == :title || mode == :game_over || mode == :victory
      start_game.call if game.pressed?(Raylib::KEY_ENTER) || game.pressed?(Raylib::KEY_SPACE)
      next
    end

    if mode == :stage_clear
      clear_timer += frame
      if clear_timer >= 1.4
        stage += 1
        best_stage = [best_stage, stage].max
        fill_board.call
        mode = :playing
        message = "Stage #{stage} — more colors, less room!"
      end
      next
    end

    paused = !paused if game.pressed?(Raylib::KEY_P)
    next if paused
    next unless mode == :playing

    if projectile
      projectile[:x] += projectile[:vx] * frame
      projectile[:y] += projectile[:vy] * frame
      if projectile[:x] <= BubbleVault::WALL_LEFT + BubbleVault::RADIUS
        projectile[:x] = BubbleVault::WALL_LEFT + BubbleVault::RADIUS
        projectile[:vx] = projectile[:vx].abs
      elsif projectile[:x] >= BubbleVault::WALL_RIGHT - BubbleVault::RADIUS
        projectile[:x] = BubbleVault::WALL_RIGHT - BubbleVault::RADIUS
        projectile[:vx] = -projectile[:vx].abs
      end
      collision = projectile[:y] <= BubbleVault::TOP + BubbleVault::RADIUS ||
                  bubbles.any? do |(row, col), _color|
                    x, y = center_for.call(row, col)
                    Math.hypot(projectile[:x] - x, projectile[:y] - y) < BubbleVault::DIAMETER - 2
                  end
      if collision
        cell = find_attachment.call(projectile[:x], projectile[:y])
        if cell
          bubbles[cell] = projectile[:color]
          removed = remove_matches.call(cell)
          if removed.zero?
            shots += 1
            if shots >= shots_to_drop
              shots = 0
              add_pressure_row.call
            end
          end
          projectile = nil
          if bubbles.empty? && mode == :playing
            if stage >= BubbleVault::MAX_STAGES
              mode = :victory
              record_score.call
            else
              mode = :stage_clear
              clear_timer = 0.0
              record_score.call
            end
          end
        else
          mode = :game_over
          record_score.call
        end
      end
    end

    mouse = game.mouse
    if mouse.y < BubbleVault::SHOOTER_Y - 12
      aim_angle = Math.atan2(mouse.x - BubbleVault::SHOOTER_X,
                             BubbleVault::SHOOTER_Y - mouse.y).clamp(-1.35, 1.35)
    end
    aim_angle += (game.key?(Raylib::KEY_RIGHT) ? 1 : 0) * frame * 1.5
    aim_angle -= (game.key?(Raylib::KEY_LEFT) ? 1 : 0) * frame * 1.5
    aim_angle = aim_angle.clamp(-1.35, 1.35)

    if !projectile && game.pressed?(Raylib::KEY_X)
      current_color, next_color = next_color, current_color
    end
    if !projectile && (game.pressed?(Raylib::KEY_SPACE) || game.click?)
      speed = 600.0
      projectile = {
        x: BubbleVault::SHOOTER_X, y: BubbleVault::SHOOTER_Y - 25,
        vx: Math.sin(aim_angle) * speed, vy: -Math.cos(aim_angle) * speed,
        color: current_color
      }
      current_color = next_color
      color_count = [3 + (stage - 1) / 2, BubbleVault::COLORS.length].min
      next_color = Random.rand(color_count)
    end
  end

  game.on_close { record_score.call }

  game.draw do
    Raylib.DrawRectangleRounded([BubbleVault::WALL_LEFT, 58,
                                 BubbleVault::WALL_RIGHT - BubbleVault::WALL_LEFT,
                                 BubbleVault::SHOOTER_Y - 58], 0.035, 8,
                                Raylib.Fade(Raylib::BLACK, 0.45))
    Raylib.DrawLine(BubbleVault::WALL_LEFT, BubbleVault::TOP + BubbleVault::RADIUS,
                    BubbleVault::WALL_RIGHT, BubbleVault::TOP + BubbleVault::RADIUS,
                    Raylib.Fade(Raylib::SKYBLUE, 0.45))
    danger_y = BubbleVault::SHOOTER_Y - 70
    Raylib.DrawLineEx([BubbleVault::WALL_LEFT, danger_y], [BubbleVault::WALL_RIGHT, danger_y],
                      2.0, Raylib.Fade(Raylib::RED, 0.55))

    bubbles.each do |(row, col), color|
      x, y = center_for.call(row, col)
      Raylib.DrawCircle(x.to_i, y.to_i, BubbleVault::RADIUS, BubbleVault::COLORS[color])
      Raylib.DrawCircle(x.to_i - 6, y.to_i - 7, 5, Raylib.Fade(Raylib::WHITE, 0.7))
      Raylib.DrawCircleLines(x.to_i, y.to_i, BubbleVault::RADIUS, Raylib.Fade(Raylib::WHITE, 0.5))
    end

    Raylib.DrawLineEx([BubbleVault::SHOOTER_X, BubbleVault::SHOOTER_Y - 25],
                      [BubbleVault::SHOOTER_X + Math.sin(aim_angle) * 90,
                       BubbleVault::SHOOTER_Y - 25 - Math.cos(aim_angle) * 90],
                      4.0, Raylib.Fade(Raylib::WHITE, 0.75))
    Raylib.DrawCircle(BubbleVault::SHOOTER_X.to_i, BubbleVault::SHOOTER_Y.to_i, 34, Raylib::DARKGRAY)
    Raylib.DrawCircle(BubbleVault::SHOOTER_X.to_i, BubbleVault::SHOOTER_Y.to_i, 27, Raylib::SKYBLUE)
    Raylib.DrawCircle(BubbleVault::SHOOTER_X.to_i, BubbleVault::SHOOTER_Y.to_i, 17,
                      BubbleVault::COLORS[current_color])
    Raylib.DrawCircle(BubbleVault::SHOOTER_X.to_i + 54, BubbleVault::SHOOTER_Y.to_i + 8, 12,
                      BubbleVault::COLORS[next_color])
    Raylib.DrawCircleLines(BubbleVault::SHOOTER_X.to_i + 54, BubbleVault::SHOOTER_Y.to_i + 8,
                           13, Raylib::WHITE)
    if projectile
      Raylib.DrawCircle(projectile[:x].to_i, projectile[:y].to_i, BubbleVault::RADIUS,
                        BubbleVault::COLORS[projectile[:color]])
      Raylib.DrawCircle(projectile[:x].to_i - 5, projectile[:y].to_i - 6, 4,
                        Raylib.Fade(Raylib::WHITE, 0.7))
    end
  end

  game.draw_ui do
    game.rect(0, 0, game.width, 52, Raylib.Fade(Raylib::BLACK, 0.8))
    game.text("BUBBLE VAULT   STAGE #{stage}/#{BubbleVault::MAX_STAGES}",
              16, 13, size: 22, color: Raylib::GOLD)
    game.text("Score #{score}   Best #{best_score}   Record stage #{best_stage}",
              game.width * 0.72, 17, size: 17, color: Raylib::RAYWHITE, center: true)
    game.text("Mouse aim   Click/Space shoot   X swap   P pause",
              game.width / 2, game.height - 24, size: 16,
              color: Raylib::LIGHTGRAY, center: true)
    game.text("#{BubbleVault::COLOR_NAMES[current_color]} bubble   Next: #{BubbleVault::COLOR_NAMES[next_color]}",
              game.width / 2, game.height - 48, size: 14,
              color: Raylib::SKYBLUE, center: true)

    overlay = if mode == :title
                ["BUBBLE VAULT", "Match 3 or more. Clear each board before the ceiling presses down.",
                 "Enter or Space: start"]
              elsif mode == :game_over
                ["VAULT SEALED", "Score #{score}   Best #{best_score}   Furthest stage #{best_stage}",
                 "Enter: try again"]
              elsif mode == :victory
                ["VAULT CLEARED!", "Five stages conquered. Final score: #{score}",
                 "Enter: play again"]
              elsif mode == :stage_clear
                ["BOARD CLEARED!", "Next stage is loading...", ""]
              elsif paused
                ["PAUSED", "The bubbles are on hold.", "Press P to resume"]
              end
    if overlay
      game.rect(0, game.height / 2 - 77, game.width, 154,
                Raylib.Fade(Raylib::BLACK, 0.9))
      game.text(overlay[0], game.width / 2, game.height / 2 - 50,
                size: 31, color: Raylib::GOLD, center: true)
      game.text(overlay[1], game.width / 2, game.height / 2 - 3,
                size: 16, color: Raylib::RAYWHITE, center: true)
      game.text(overlay[2], game.width / 2, game.height / 2 + 36,
                size: 17, color: Raylib::SKYBLUE, center: true) unless overlay[2].empty?
    end
  end
end

module ClockworkKeep
  TILE = 48
  LEVELS = [
    {
      name: "The Practice Hall",
      rows: [
        "###########",
        "#         #",
        "#   .     #",
        "#   $     #",
        "#   @     #",
        "#         #",
        "###########"
      ]
    },
    {
      name: "Twin Seals",
      rows: [
        "#############",
        "#           #",
        "# . $   $ . #",
        "#   #   #   #",
        "#   # @ #   #",
        "#           #",
        "#############"
      ]
    },
    {
      name: "The Long Gallery",
      rows: [
        "#############",
        "#           #",
        "# . $   $ . #",
        "#   ###     #",
        "#     @     #",
        "#           #",
        "#############"
      ]
    },
    {
      name: "The Fourfold Vault",
      rows: [
        "###############",
        "#             #",
        "# . $   $   . #",
        "#             #",
        "#   $     $   #",
        "# .       .   #",
        "#      @      #",
        "###############"
      ]
    }
  ].freeze
end

Selenite::Game.run(title: "Clockwork Keep", width: 960, height: 600,
                   audio: false, background: Raylib::DARKBLUE) do |game|
  records = game.storage(path: File.join(__dir__, "game-data", "clockwork-keep"),
                         partition_size: 8).table("records")
  records.insert(cleared: 0, best_moves: nil) unless records[0]
  record = records[0]
  best_cleared = record["cleared"]
  best_moves = record["best_moves"]
  level_index = 0
  player = [0, 0]
  boxes = []
  goals = []
  walls = []
  undo_stack = []
  moves = 0
  total_moves = 0
  mode = :title
  message = ""

  load_level = lambda do
    level = ClockworkKeep::LEVELS[level_index]
    walls = []
    boxes = []
    goals = []
    level[:rows].each_with_index do |row, y|
      row.chars.each_with_index do |cell, x|
        case cell
        when "#" then walls << [x, y]
        when "@", "+" then player = [x, y]
        when "$", "*" then boxes << [x, y]
        end
        goals << [x, y] if [".", "+", "*"].include?(cell)
      end
    end
    raise "Level #{level_index + 1} has mismatched boxes and goals" unless boxes.length == goals.length
    undo_stack = []
    moves = 0
  end

  start_game = lambda do
    level_index = 0
    total_moves = 0
    load_level.call
    mode = :playing
  end

  save_record = lambda do
    records.update(0) do |row|
      row["cleared"] = [row["cleared"], best_cleared].max
      if best_moves && (!row["best_moves"] || best_moves < row["best_moves"])
        row["best_moves"] = best_moves
      end
    end
    game.save
  end

  load_level.call
  game.update do
    if mode == :title || mode == :victory
      start_game.call if game.pressed?(Raylib::KEY_ENTER) || game.pressed?(Raylib::KEY_SPACE)
      next
    elsif mode == :level_clear
      if game.pressed?(Raylib::KEY_ENTER) || game.pressed?(Raylib::KEY_SPACE)
        if level_index + 1 == ClockworkKeep::LEVELS.length
          best_cleared = [best_cleared, ClockworkKeep::LEVELS.length].max
          best_moves = best_moves ? [best_moves, total_moves].min : total_moves
          save_record.call
          mode = :victory
        else
          level_index += 1
          load_level.call
          mode = :playing
        end
      end
      next
    end

    direction = if game.pressed?(Raylib::KEY_UP) || game.pressed?(Raylib::KEY_W)
                  [0, -1]
                elsif game.pressed?(Raylib::KEY_DOWN) || game.pressed?(Raylib::KEY_S)
                  [0, 1]
                elsif game.pressed?(Raylib::KEY_LEFT) || game.pressed?(Raylib::KEY_A)
                  [-1, 0]
                elsif game.pressed?(Raylib::KEY_RIGHT) || game.pressed?(Raylib::KEY_D)
                  [1, 0]
                end

    if game.pressed?(Raylib::KEY_R)
      total_moves -= moves
      load_level.call
      message = "Room reset."
    elsif game.pressed?(Raylib::KEY_Z) && !undo_stack.empty?
      snapshot = undo_stack.pop
      player = snapshot[:player]
      boxes = snapshot[:boxes]
      moves = snapshot[:moves]
      total_moves -= 1
      message = "Last move undone."
    elsif direction
      dx, dy = direction
      destination = [player[0] + dx, player[1] + dy]
      beyond = [destination[0] + dx, destination[1] + dy]
      next if walls.include?(destination)
      box_index = boxes.index(destination)
      next if box_index && (walls.include?(beyond) || boxes.include?(beyond))

      undo_stack << { player: player.dup, boxes: boxes.map(&:dup), moves: moves }
      player = destination
      boxes[box_index] = beyond if box_index
      moves += 1
      total_moves += 1
      if goals.all? { |goal| boxes.include?(goal) }
        mode = :level_clear
        best_cleared = [best_cleared, level_index + 1].max
        message = "Room cleared in #{moves} moves."
        save_record.call
      end
    end
  end

  game.on_close { save_record.call }

  game.draw do
    level = ClockworkKeep::LEVELS[level_index]
    map_width = level[:rows].map(&:length).max
    map_height = level[:rows].length
    origin_x = (game.width - map_width * ClockworkKeep::TILE) / 2
    origin_y = (game.height - map_height * ClockworkKeep::TILE) / 2 + 12

    map_height.times do |y|
      map_width.times do |x|
        px = origin_x + x * ClockworkKeep::TILE
        py = origin_y + y * ClockworkKeep::TILE
        if walls.include?([x, y])
          Raylib.DrawRectangle(px, py, ClockworkKeep::TILE - 2, ClockworkKeep::TILE - 2, Raylib::BROWN)
          Raylib.DrawRectangle(px + 5, py + 5, ClockworkKeep::TILE - 12, ClockworkKeep::TILE - 12, Raylib::DARKBROWN)
        else
          Raylib.DrawRectangle(px, py, ClockworkKeep::TILE - 2, ClockworkKeep::TILE - 2, Raylib.Fade(Raylib::SKYBLUE, 0.1))
          Raylib.DrawRectangleLines(px, py, ClockworkKeep::TILE - 2, ClockworkKeep::TILE - 2, Raylib.Fade(Raylib::WHITE, 0.12))
        end
      end
    end

    goals.each do |x, y|
      Raylib.DrawCircle(origin_x + x * ClockworkKeep::TILE + 23,
                        origin_y + y * ClockworkKeep::TILE + 23, 8, Raylib::GOLD)
      Raylib.DrawCircleLines(origin_x + x * ClockworkKeep::TILE + 23,
                             origin_y + y * ClockworkKeep::TILE + 23, 12, Raylib::ORANGE)
    end
    boxes.each do |x, y|
      color = goals.include?([x, y]) ? Raylib::LIME : Raylib::ORANGE
      Raylib.DrawRectangleRounded([origin_x + x * ClockworkKeep::TILE + 6,
                                   origin_y + y * ClockworkKeep::TILE + 6, 34, 34],
                                  0.18, 4, color)
      Raylib.DrawRectangleLinesEx([origin_x + x * ClockworkKeep::TILE + 6,
                                   origin_y + y * ClockworkKeep::TILE + 6, 34, 34],
                                  2.0, Raylib::DARKBROWN)
    end
    Raylib.DrawCircle(origin_x + player[0] * ClockworkKeep::TILE + 23,
                      origin_y + player[1] * ClockworkKeep::TILE + 23, 15, Raylib::SKYBLUE)
    Raylib.DrawCircle(origin_x + player[0] * ClockworkKeep::TILE + 18,
                      origin_y + player[1] * ClockworkKeep::TILE + 20, 2, Raylib::WHITE)
    Raylib.DrawCircle(origin_x + player[0] * ClockworkKeep::TILE + 28,
                      origin_y + player[1] * ClockworkKeep::TILE + 20, 2, Raylib::WHITE)
  end

  game.draw_ui do
    game.rect(0, 0, game.width, 68, Raylib.Fade(Raylib::BLACK, 0.86))
    game.text("CLOCKWORK KEEP", 18, 10, size: 23, color: Raylib::GOLD)
    game.text("Room #{level_index + 1}/#{ClockworkKeep::LEVELS.length}: #{ClockworkKeep::LEVELS[level_index][:name]}",
              18, 40, size: 16, color: Raylib::RAYWHITE)
    game.text("Moves #{moves}   Total #{total_moves}   Best #{best_moves || '--'}",
              game.width - 230, 24, size: 16, color: Raylib::SKYBLUE)
    game.text("Arrows/WASD move   Z undo   R reset room   Esc quit",
              game.width / 2, game.height - 25, size: 16,
              color: Raylib::RAYWHITE, center: true)

    overlay = case mode
              when :title then ["CLOCKWORK KEEP", "Push every brass crate onto a gold seal. Crates cannot be pulled.",
                                "Enter or Space: begin"]
              when :level_clear then ["ROOM CLEARED", "#{moves} moves. Undo remains available until the next room.",
                                      "Enter or Space: continue"]
              when :victory then ["THE KEEP IS OPEN", "You solved all four rooms in #{total_moves} moves.",
                                  "Enter: play again"]
              end
    if overlay
      game.rect(0, game.height / 2 - 72, game.width, 144, Raylib.Fade(Raylib::BLACK, 0.9))
      game.text(overlay[0], game.width / 2, game.height / 2 - 46,
                size: 30, color: Raylib::GOLD, center: true)
      game.text(overlay[1], game.width / 2, game.height / 2 - 2,
                size: 16, color: Raylib::RAYWHITE, center: true)
      game.text(overlay[2], game.width / 2, game.height / 2 + 34,
                size: 17, color: Raylib::SKYBLUE, center: true)
    end
  end
end

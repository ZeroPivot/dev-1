module Brickbreaker
  WIDTH = 960
  HEIGHT = 600
  BALL_RADIUS = 9.0
  PADDLE_Y = 548.0
  PADDLE_HEIGHT = 16.0
  PADDLE_SPEED = 520.0
  MAX_STAGES = 12
  BRICK_WIDTH = 74.0
  BRICK_HEIGHT = 22.0
  BRICK_GAP = 7.0
  PATTERNS = [
    [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
    [0, 1, 1, 2, 2, 2, 2, 1, 1, 0],
    [1, 1, 2, 2, 3, 3, 2, 2, 1, 1],
    [0, 2, 2, 1, 3, 3, 1, 2, 2, 0],
    [1, 2, 3, 2, 1, 1, 2, 3, 2, 1],
    [0, 1, 2, 3, 3, 3, 3, 2, 1, 0]
  ].freeze
end

Selenite::Game.run(title: "Brickbreaker", width: Brickbreaker::WIDTH,
                   height: Brickbreaker::HEIGHT, audio: false, background: Raylib::BLACK) do |game|
  records = game.storage(path: File.join(__dir__, "game-data", "brickbreaker"),
                         partition_size: 8).table("records")
  records.insert(best_score: 0, best_stage: 1) unless records[0]
  best_score = records[0]["best_score"]
  best_stage = records[0]["best_stage"]
  paddle = { x: Brickbreaker::WIDTH / 2.0, width: 116.0 }
  ball = { x: paddle[:x], y: Brickbreaker::PADDLE_Y - 15,
           vx: 0.0, vy: 0.0, attached: true }
  bricks = []
  powerups = []
  score = 0
  lives = 3
  stage = 1
  mode = :title
  paused = false
  message = "Space launches the ball."
  message_timer = 0.0

  build_stage = lambda do
    bricks = []
    Brickbreaker::PATTERNS.each_with_index do |row, row_index|
      row.each_with_index do |durability, col|
        next if durability.zero?
        hp = [durability + (stage - 1) / 3, 4].min
        x = (Brickbreaker::WIDTH - 10 * Brickbreaker::BRICK_WIDTH -
             9 * Brickbreaker::BRICK_GAP) / 2 + col * (Brickbreaker::BRICK_WIDTH + Brickbreaker::BRICK_GAP)
        y = 88 + row_index * (Brickbreaker::BRICK_HEIGHT + 8)
        bricks << { x: x, y: y, hp: hp, max_hp: hp }
      end
    end
  end

  reset_ball = lambda do
    ball = { x: paddle[:x], y: Brickbreaker::PADDLE_Y - 15,
             vx: 0.0, vy: 0.0, attached: true }
  end

  start_game = lambda do
    score = 0
    lives = 3
    stage = 1
    paddle[:width] = 116.0
    powerups = []
    paused = false
    build_stage.call
    reset_ball.call
    mode = :playing
    message = "Space launches. Keep the ball in play!"
    message_timer = 3.0
  end

  save_record = lambda do
    records.update(0) do |row|
      row["best_score"] = [row["best_score"], best_score].max
      row["best_stage"] = [row["best_stage"], best_stage].max
    end
    game.save
  end

  build_stage.call
  game.update do |dt|
    frame = [dt, 0.05].min
    message_timer = [message_timer - frame, 0.0].max
    if mode == :title || mode == :game_over || mode == :victory
      start_game.call if game.pressed?(Raylib::KEY_ENTER) || game.pressed?(Raylib::KEY_SPACE)
      next
    end
    paused = !paused if game.pressed?(Raylib::KEY_P)
    if game.pressed?(Raylib::KEY_R)
      start_game.call
      next
    end
    next if paused

    direction = (game.key?(Raylib::KEY_RIGHT) || game.key?(Raylib::KEY_D) ? 1.0 : 0.0) -
                (game.key?(Raylib::KEY_LEFT) || game.key?(Raylib::KEY_A) ? 1.0 : 0.0)
    paddle[:x] = (paddle[:x] + direction * Brickbreaker::PADDLE_SPEED * frame)
                 .clamp(paddle[:width] / 2, Brickbreaker::WIDTH - paddle[:width] / 2)

    if ball[:attached]
      ball[:x] = paddle[:x]
      ball[:y] = Brickbreaker::PADDLE_Y - 15
      if game.pressed?(Raylib::KEY_SPACE)
        angle = (paddle[:x] - Brickbreaker::WIDTH / 2) / (Brickbreaker::WIDTH / 2) * 0.65
        ball[:vx] = Math.sin(angle) * 310
        ball[:vy] = -Math.cos(angle) * 310
        ball[:attached] = false
      end
      next
    end

    previous_x = ball[:x]
    previous_y = ball[:y]
    ball[:x] += ball[:vx] * frame
    ball[:y] += ball[:vy] * frame
    if ball[:x] < Brickbreaker::BALL_RADIUS
      ball[:x] = Brickbreaker::BALL_RADIUS
      ball[:vx] = ball[:vx].abs
    elsif ball[:x] > Brickbreaker::WIDTH - Brickbreaker::BALL_RADIUS
      ball[:x] = Brickbreaker::WIDTH - Brickbreaker::BALL_RADIUS
      ball[:vx] = -ball[:vx].abs
    end
    if ball[:y] < 64 + Brickbreaker::BALL_RADIUS
      ball[:y] = 64 + Brickbreaker::BALL_RADIUS
      ball[:vy] = ball[:vy].abs
    end

    paddle_rect = [paddle[:x] - paddle[:width] / 2, Brickbreaker::PADDLE_Y,
                   paddle[:width], Brickbreaker::PADDLE_HEIGHT]
    if ball[:vy] > 0 && Raylib.CheckCollisionCircleRec(
      Raylib::Vector2.create(ball[:x], ball[:y]), Brickbreaker::BALL_RADIUS, paddle_rect
    )
      offset = ((ball[:x] - paddle[:x]) / (paddle[:width] / 2)).clamp(-0.9, 0.9)
      speed = Math.hypot(ball[:vx], ball[:vy])
      ball[:vx] = offset * speed * 0.9
      ball[:vy] = -Math.sqrt([speed * speed - ball[:vx] * ball[:vx], 1].max)
      ball[:y] = Brickbreaker::PADDLE_Y - Brickbreaker::BALL_RADIUS
    end

    hit_brick = nil
    bricks.each do |brick|
      rect = [brick[:x], brick[:y], Brickbreaker::BRICK_WIDTH, Brickbreaker::BRICK_HEIGHT]
      next unless Raylib.CheckCollisionCircleRec(
        Raylib::Vector2.create(ball[:x], ball[:y]), Brickbreaker::BALL_RADIUS, rect
      )
      hit_brick = brick
      break
    end
    if hit_brick
      horizontal_overlap = [ball[:x] - hit_brick[:x], hit_brick[:x] + Brickbreaker::BRICK_WIDTH - ball[:x]].min
      vertical_overlap = [ball[:y] - hit_brick[:y], hit_brick[:y] + Brickbreaker::BRICK_HEIGHT - ball[:y]].min
      if previous_x < hit_brick[:x] || previous_x > hit_brick[:x] + Brickbreaker::BRICK_WIDTH
        ball[:vx] *= -1
      else
        ball[:vy] *= -1
      end
      if horizontal_overlap < vertical_overlap && previous_y.between?(hit_brick[:y], hit_brick[:y] + Brickbreaker::BRICK_HEIGHT)
        ball[:vy] *= -1
        ball[:vx] *= -1 if previous_x < hit_brick[:x] || previous_x > hit_brick[:x] + Brickbreaker::BRICK_WIDTH
      end
      hit_brick[:hp] -= 1
      if hit_brick[:hp] <= 0
        score += 50 * hit_brick[:max_hp]
        if Random.rand < 0.12
          powerups << { x: hit_brick[:x] + Brickbreaker::BRICK_WIDTH / 2,
                        y: hit_brick[:y], kind: [:wide, :slow, :life].sample }
        end
        bricks.delete(hit_brick)
      else
        score += 10
      end
    end

    powerups.each do |drop|
      drop[:y] += 150 * frame
      next unless (drop[:x] - paddle[:x]).abs < paddle[:width] / 2 + 10 &&
                  drop[:y] >= Brickbreaker::PADDLE_Y - 8 && drop[:y] <= Brickbreaker::PADDLE_Y + 18
      case drop[:kind]
      when :wide
        paddle[:width] = 160.0
        message = "Wide paddle!"
      when :slow
        ball[:vx] *= 0.75
        ball[:vy] *= 0.75
        message = "Time slows down."
      when :life
        lives = [lives + 1, 5].min
        message = "Extra life!"
      end
      message_timer = 1.5
      drop[:y] = Brickbreaker::HEIGHT + 50
    end
    powerups.reject! { |drop| drop[:y] > Brickbreaker::HEIGHT }

    if ball[:y] > Brickbreaker::HEIGHT + Brickbreaker::BALL_RADIUS
      lives -= 1
      if lives <= 0
        mode = :game_over
        best_score = [best_score, score].max
        best_stage = [best_stage, stage].max
      else
        reset_ball.call
        message = "Life lost. Space to serve again."
        message_timer = 2.0
      end
    end

    if bricks.empty? && mode == :playing
      best_score = [best_score, score].max
      if stage == Brickbreaker::MAX_STAGES
        mode = :victory
        best_stage = [best_stage, stage].max
        save_record.call
      else
        stage += 1
        best_stage = [best_stage, stage].max
        paddle[:width] = [paddle[:width], 116.0].min
        build_stage.call
        reset_ball.call
        message = "Stage #{stage} ready. Space to serve!"
        message_timer = 2.0
      end
    end
  end

  game.on_close { save_record.call }

  game.draw do
    10.times do |index|
      x = 28 + index * 98
      Raylib.DrawLine(x, 68, x, Brickbreaker::HEIGHT - 24, Raylib.Fade(Raylib::SKYBLUE, 0.08))
    end
    bricks.each do |brick|
      color = case brick[:hp]
              when 1 then Raylib::SKYBLUE
              when 2 then Raylib::ORANGE
              when 3 then Raylib::VIOLET
              else Raylib::RED
              end
      rect = [brick[:x], brick[:y], Brickbreaker::BRICK_WIDTH, Brickbreaker::BRICK_HEIGHT]
      Raylib.DrawRectangleRounded(rect, 0.16, 4, color)
      Raylib.DrawRectangleLinesEx(rect, 1.0, Raylib.Fade(Raylib::WHITE, 0.55))
      Raylib.DrawRectangle(brick[:x] + 5, brick[:y] + 4, Brickbreaker::BRICK_WIDTH - 10, 3,
                           Raylib.Fade(Raylib::WHITE, 0.5))
    end
    powerups.each do |drop|
      color, label = case drop[:kind]
                     when :wide then [Raylib::LIME, "W"]
                     when :slow then [Raylib::VIOLET, "S"]
                     else [Raylib::GOLD, "+"]
                     end
      Raylib.DrawCircle(drop[:x].to_i, drop[:y].to_i, 12, color)
      game.text(label, drop[:x] - 5, drop[:y] - 7, size: 15, color: Raylib::BLACK)
    end
    Raylib.DrawRectangleRounded([paddle[:x] - paddle[:width] / 2, Brickbreaker::PADDLE_Y,
                                 paddle[:width], Brickbreaker::PADDLE_HEIGHT],
                                0.5, 6, Raylib::RAYWHITE)
    Raylib.DrawCircle(ball[:x].to_i, ball[:y].to_i, Brickbreaker::BALL_RADIUS, Raylib::GOLD)
  end

  game.draw_ui do
    game.rect(0, 0, game.width, 56, Raylib.Fade(Raylib::BLACK, 0.82))
    game.text("BRICKBREAKER   STAGE #{stage}", 16, 14, size: 22, color: Raylib::GOLD)
    game.text("Score #{score}   Best #{best_score}   Lives #{lives}",
              game.width * 0.72, 18, size: 18, color: Raylib::RAYWHITE, center: true)
    game.text("A/D or arrows move   Space launch   P pause   R restart",
              game.width / 2, game.height - 24, size: 15,
              color: Raylib::LIGHTGRAY, center: true)
    if mode == :title || mode == :game_over || mode == :victory || paused
      title, detail, prompt = if mode == :title
                                ["BRICKBREAKER", "Break the colored walls. Catch falling upgrades and keep the ball alive.",
                                 "Press Enter or Space to start"]
                              elsif mode == :game_over
                                ["GAME OVER", "Score #{score}   Best #{best_score}   Best stage #{best_stage}",
                                 "Press Enter to try again"]
                              elsif mode == :victory
                                ["WALLS CLEARED!", "You cleared all #{Brickbreaker::MAX_STAGES} stages.",
                                 "Press Enter to play again"]
                              else
                                ["PAUSED", "The ball waits for you.", "Press P to resume"]
                              end
      game.rect(0, game.height / 2 - 76, game.width, 152, Raylib.Fade(Raylib::BLACK, 0.9))
      game.text(title, game.width / 2, game.height / 2 - 49,
                size: 31, color: Raylib::GOLD, center: true)
      game.text(detail, game.width / 2, game.height / 2 - 3,
                size: 16, color: Raylib::RAYWHITE, center: true)
      game.text(prompt, game.width / 2, game.height / 2 + 34,
                size: 17, color: Raylib::SKYBLUE, center: true)
    elsif ball[:attached] && message_timer > 0
      game.text(message, game.width / 2, game.height - 54,
                size: 16, color: Raylib::SKYBLUE, center: true)
    end
  end
end

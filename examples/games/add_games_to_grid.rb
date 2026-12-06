source_dir = File.expand_path(__dir__)
grid = Selenite.grid
game_files = Dir.glob(File.join(source_dir, "*.rb")).sort.reject do |path|
  File.basename(path) == "add_games_to_grid.rb"
end
existing_names = grid.cells.flat_map { |cell| grid.items(cell.col, cell.row) }
                    .filter_map { |cell| File.basename(cell.path) if cell.path }
added = []
skipped = []
col = 0

game_files.each do |path|
  name = File.basename(path)
  if existing_names.include?(name)
    skipped << name
    next
  end
  col = grid.next_free(col, 0)
  grid.import(col, 0, path)
  added << name
  existing_names << name
  col += 1
end

Selenite.save
puts "Added #{added.length} game examples to row 0: #{added.join(', ')}" unless added.empty?
puts "Already in this grid: #{skipped.join(', ')}" unless skipped.empty?

require 'coverage'
require 'json'

Coverage.start(lines: true, branches: true, methods: true)
at_exit do
  root = File.expand_path('../../lib', __dir__) + '/'
  counts = {}
  Coverage.result.each do |path, data|
    next unless path.start_with?(root)
    file = path.delete_prefix(root)
    data[:lines].each_with_index { |n, i| counts[[file, 'line', i+1]] = n if n }
    data[:branches].each do |base, edges|
      edges.each { |edge, n| counts[[file, 'branch', base[2], base[1], edge[0], edge[1]]] = n }
    end
    data[:methods].each { |key, n| counts[[file, 'method', key[2], key[1]]] = n }
  end
  File.open(ENV.fetch('GHE_COVERAGE'), 'a') do |io|
    io.flock(File::LOCK_EX)
    io.puts(JSON.generate([ENV.fetch('GHE_CASE', 'unit'), counts.to_a]))
  end
end

# Mutate the same operator families as upstream's Mull configuration.
require 'ripper'
require 'json'
require 'tmpdir'
require 'fileutils'
require 'set'

operators = { '==' => '!=', '!=' => '==', '>=' => '>', '<=' => '<',
              '>' => '>=', '<' => '<=', '&&' => '||', '||' => '&&' }
invocations = Hash.new(0)
cases = Hash.new { |hash, key| hash[key] = Set.new }
File.foreach('coverage/results.jsonl') do |line|
  name, entries = JSON.parse(line)
  invocations[name] += 1
  entries.each do |(file, kind, number), hits|
    cases[[file, number]] << name if kind == 'line' && hits.positive?
  end
end

queue = Queue.new
Dir['lib/**/*.rb'].each do |path|
  original = File.binread(path)
  Ripper.lex(original).each do |(line, offset), type, token, _|
    next unless type == :on_op && operators.key?(token)
    replacement = operators.fetch(token)
    lines = original.lines
    lines.fetch(line - 1)[offset, token.bytesize] = replacement
    # In a class declaration, < denotes inheritance. Mutating it produces
    # invalid Ruby, which no behavioral test can meaningfully detect.
    next unless Ripper.sexp(lines.join)

    queue << [path, line, offset, token, replacement]
  end
end
abort 'No mutants found' if queue.empty?

expected = queue.size
workers = Integer(ENV.fetch('MUTATION_JOBS', 4))
abort 'MUTATION_JOBS must be positive' unless workers.positive?
queue.close
results = []
workers.times.map do
  Thread.new do
    Dir.mktmpdir('ghe-mutant') do |root|
      FileUtils.cp_r(%w[lib bin test VERSION], root)
      while (mutation = queue.pop)
        path, line, offset, old, replacement = mutation
        lines = File.binread(path).lines
        source = lines.fetch(line - 1)
        abort "Source changed at #{path}:#{line}" unless source.byteslice(offset, old.bytesize) == old
        source[offset, old.bytesize] = replacement
        File.binwrite(File.join(root, path), lines.join)
        file = path.delete_prefix('lib/')
        names = cases[[file, line]].to_a
        # MRI attributes continuation expressions to the start of the statement.
        names = cases.select { |(f, _), _| f == file }.values.flat_map(&:to_a).uniq if names.empty?
        names.sort_by! { |name| [name == 'unit' ? 0 : 1, invocations[name]] }
        killed_by = names.find do |name|
          Dir.mktmpdir do |sandbox|
            command = name == 'unit' ? [RbConfig.ruby, 'test/unit.rb'] : ['sh', 'test/run.sh', '--run-test', name, sandbox]
            system({'GIT_HOOKS_EXT_BIN' => File.join(root, 'bin/git-hooks-ext')}, *command,
                   chdir: root, out: File::NULL, err: File::NULL)
            ![0, 77].include?($?.exitstatus)
          end
        end
        FileUtils.cp(path, File.join(root, path))
        results << {mutation: mutation, killed_by: killed_by}
        puts "Survived: #{mutation.inspect}" unless killed_by
      end
    end
  end
end.each(&:value)
abort 'Incomplete mutation run' unless results.size == expected
results.sort_by! { |entry| entry[:mutation] }
FileUtils.mkdir_p('mutation')
File.write('mutation/report.json', JSON.pretty_generate(results))
killed = results.count { |entry| entry[:killed_by] }
puts "#{killed}/#{results.size} mutants killed"
exit(killed == results.size)

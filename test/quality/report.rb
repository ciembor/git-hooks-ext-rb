require 'json'

totals = Hash.new(0)
File.foreach(ARGV.fetch(0)) do |line|
  _, entries = JSON.parse(line)
  entries.each { |key, count| totals[key] += count }
end
abort 'No coverage data' if totals.empty?
observed = totals.keys.map(&:first).uniq
expected = Dir['lib/**/*.rb'].map { |file| file.delete_prefix('lib/') }
absent = expected - observed
abort "Source files missing from coverage: #{absent.join(', ')}" unless absent.empty?
missing = totals.select { |_, n| n.zero? }
summary = {}
totals.keys.group_by { |key| key[1] }.each do |kind, keys|
  covered = keys.count { |key| totals[key].positive? }
  summary[kind] = { covered: covered, total: keys.size }
  puts "#{kind}: #{covered}/#{keys.size}"
end
report = { summary: summary, uncovered: missing.keys }
File.write(File.join(File.dirname(ARGV.fetch(0)), 'report.json'), JSON.pretty_generate(report))
missing.each_key { |key| puts key.join(' ') }
abort 'Coverage below 100%' unless missing.empty?

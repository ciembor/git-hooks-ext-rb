require 'rake'
task :test do
  ruby 'test/unit.rb'
  ruby_bin = File.expand_path('bin/git-hooks-ext', __dir__)
  sh({'GIT_HOOKS_EXT_BIN' => ruby_bin}, 'sh', 'test/run.sh')
end
task default: :test

desc 'Measure line, method and branch coverage across all helper processes'
task :coverage do
  mkdir_p 'coverage'
  path = File.expand_path('coverage/results.jsonl')
  File.write(path, '')
  require 'shellwords'
  collector = File.expand_path('test/quality/collect.rb').shellescape
  sh({'GHE_COVERAGE' => path, 'RUBYOPT' => "#{ENV['RUBYOPT']} -r#{collector}"}, RbConfig.ruby, '-S', 'rake', 'test')
  ruby 'test/quality/report.rb', path
end

desc 'Run comparison, boundary and logical mutations against covering tests'
task mutation: :coverage do
  ruby 'test/quality/mutate.rb'
end

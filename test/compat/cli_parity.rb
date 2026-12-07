# Run against a built copy of the reference implementation:
# ruby test/compat/cli_parity.rb ../git-hooks-ext/git-hooks-ext
require 'open3'
require 'tmpdir'

reference = File.realpath(ARGV.fetch(0))
helpers = %w[git-hooks-ext ghe].map { |name| File.expand_path("../../bin/#{name}", __dir__) }
checks = 0

Dir.mktmpdir do |repo|
  env = { 'GIT_CONFIG_GLOBAL' => File::NULL, 'GIT_CONFIG_NOSYSTEM' => '1' }
  %w[GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE].each { |key| env[key] = nil }
  system(env, 'git', 'init', '-q', repo, exception: true)
  compare = lambda do |args, input = ''|
    run = lambda do |exe|
      out, err, status = Open3.capture3(env, exe, *args, chdir: repo, stdin_data: input, binmode: true)
      [status.exitstatus, out, err]
    end
    expected = run.call(reference)
    helpers.each do |exe|
      actual = run.call(exe)
      abort "#{exe} #{args.inspect}\ninput: #{input.inspect}\nexpected: #{expected.inspect}\nactual: #{actual.inspect}" unless actual == expected
    end
    checks += 1
  end

  [[], %w[events], %w[--version], %w[doctor], %w[list], %w[show missing],
   %w[remove missing], %w[worktree], %w[worktree list], %w[install --invalid],
   %w[uninstall --invalid], %w[add invalid name command], %w[verbose invalid]].each { |args| compare.call(args) }

  random = Random.new(2)
  names = %w[HEAD refs/heads/main refs/tags/t refs/test refs/notes/a worktrees/side/HEAD
             refs/remotes/foo FETCH_HEAD refs/stash refs/remotes/test/HEAD main-worktree/MERGE_HEAD]
  values = ['0' * 40, '0' * 64, 'a' * 40, 'ref:', 'ref:refs/heads/main', 'ref:refs/tags/t']
  60.times do
    input = Array.new(20) do
      [values.sample(random: random), values.sample(random: random), names.sample(random: random)].join(' ')
    end
    compare.call(%w[reference-transaction committed --dry-run], input.join("\n") + "\n")
  end
end
puts "#{checks} scenarios matched the C program for both command names"

require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/git_hooks_ext'

class ParityTest < Minitest::Test
  def test_unstartable_legacy_hook_fails_the_event
    Dir.mktmpdir do |dir|
      hook = File.join(dir, 'branch-created')
      File.write(hook, "#!/missing-ghe-interpreter\n")
      File.chmod(0755, hook)
      runner = GitHooksExt::HookRunner.new
      runner.stub(:value, nil) do
        runner.stub(:hook_path, hook) do
          _, err = capture_io { assert_equal 1, runner.emit('branch-created', []) }
          assert_includes err, hook
        end
      end
    end
  end

  def test_legacy_bridge_resolves_installer_symlink
    Dir.mktmpdir do |dir|
      target = File.expand_path('../bin/git-hooks-ext', __dir__)
      link = File.join(dir, 'ghe')
      File.symlink(target, link)
      config = GitHooksExt::Configuration.new
      original = $0
      begin
        $0 = link
        config.stub(:version, [2, 39, 3]) do
          config.stub(:hook_path, dir) { capture_io { assert_equal 0, config.install('--local', []) } }
        end
      ensure
        $0 = original
      end
      assert_includes File.read(File.join(dir, 'reference-transaction')), config.quote(target)
    end
  end

  def test_porcelain_preserves_nonempty_fields_until_the_path_arrives
    trees = GitHooksExt::Worktrees.new
    data = "HEAD oid\0branch refs/heads/x\0locked reason\0worktree\0worktree /one\0HEAD \0branch \0locked \0"
    trees.stub(:capture, data) do
      assert_equal [{path: '/one', head: 'oid', branch: 'refs/heads/x', locked: true, reason: 'reason'}],
                   trees.send(:worktrees)
    end
  end

  def test_failed_initial_worktree_query_stops_before_mutation
    trees = GitHooksExt::Worktrees.new
    trees.stub(:capture, nil) do
      trees.stub(:git, ->(*) { flunk 'prune must not run without the initial list' }) do
        _, err = capture_io { assert_equal 1, trees.worktree(['prune']) }
        assert_equal "git-hooks-ext: failed to list worktrees\n", err
      end
    end
  end

  def test_installer_preserves_unresolvable_program_path
    original = $0
    $0 = '/missing/git-hooks-ext'
    assert_equal $0, GitHooksExt::Configuration.new.send(:installed_program)
  ensure
    $0 = original
  end

  def test_invalid_worktree_data_reports_the_parser_error
    trees = GitHooksExt::Worktrees.new
    trees.stub(:capture, 'unterminated') do
      _, err = capture_io { assert_equal 1, trees.worktree(['prune']) }
      assert_equal "git-hooks-ext: invalid worktree list output\n", err
    end
  end
end

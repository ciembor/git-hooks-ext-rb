require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/git_hooks_ext'

class RuntimeTest < Minitest::Test
  def test_git_output_distinguishes_empty_line_from_no_output
    reader = GitHooksExt::Command.new
    { "x" * 8192 + "\nignored" => 'x' * 8192, 'tail' => 'tail', "\n" => '', '' => nil }.each do |output, expected|
      reader.stub(:capture, output) do
        actual = reader.value('--version')
        expected.nil? ? assert_nil(actual) : assert_equal(expected, actual)
      end
    end
    assert_nil reader.capture('ghe-command-that-does-not-exist')
  end

  def test_signal_is_reported_as_shell_exit_status
    _, status = Open3.capture2('sh', '-c', 'kill -TERM $$')
    _, error = capture_io { assert_equal 143, GitHooksExt::Command.new.child_status(status) }
    assert_match(/signal 15/, error)
  end

  def test_snapshot_io_failure_is_nonfatal
    Dir.mktmpdir do |root|
      snapshot = GitHooksExt::Snapshot.new
      ref = GitHooksExt::Ref.new('0' * 40, '1' * 40, 'refs/heads/topic')
      snapshot.stub(:value, root) do
        File.stub(:open, ->(*) { raise Errno::ENOSPC }) do
          _, error = capture_io { snapshot.apply([ref], 'prepared') }
          assert_match(/snapshot/, error)
        end
        assert_empty Dir.children(root)
      end
    end
  end

  def test_failed_legacy_bridge_removal_returns_failure_and_preserves_hook
    Dir.mktmpdir do |root|
      hook = File.join(root, 'reference-transaction')
      File.write(hook, "#!/bin/sh\n# git-hooks-ext legacy bridge\n")
      config = GitHooksExt::Configuration.new
      config.stub(:git, 0) do
        config.stub(:hook_path, hook) do
          File.stub(:unlink, ->(*) { raise Errno::EPERM }) do
            GitHooksExt::Configuration.stub(:new, config) do
              _, error = capture_io { assert_equal 1, GitHooksExt::CLI.new.run(['uninstall']) }
              assert_match(/permitted/i, error)
            end
          end
        end
      end
      assert File.exist?(hook)
    end
  end

  def test_porcelain_preserves_detached_bare_and_locked_entries
    output = "\0worktree /a\0bare\0locked\0\0worktree /b\0HEAD oid\0detached\0"
    trees = GitHooksExt::Worktrees.new
    trees.stub(:capture, output) do
      assert_equal [
        {path: '/a', head: '', branch: '', locked: true, reason: ''},
        {path: '/b', head: 'oid', branch: '', locked: false, reason: ''}
      ], trees.send(:worktrees)
    end
  end
end

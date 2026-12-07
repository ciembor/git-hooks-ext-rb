require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/git_hooks_ext'

class BoundariesTest < Minitest::Test
  def test_wait_status_without_an_exit_code_is_a_failure
    command = GitHooksExt::Command.new
    assert_equal 1, command.child_status(nil)
    pid = spawn('sleep', '30')
    begin
      Process.kill('STOP', pid)
      _, status = Process.waitpid2(pid, Process::WUNTRACED)
      assert_equal 1, command.child_status(status)
    ensure
      Process.kill('KILL', pid)
      Process.wait(pid)
    end
  end

  def test_snapshot_uses_only_regular_private_directory
    Dir.mktmpdir do |dir|
      snapshot = GitHooksExt::Snapshot.new
      ref = GitHooksExt::Ref.new('0'*40, '1'*40, 'topic')
      link = File.join(dir, 'link')
      File.symlink(dir, link)
      snapshot.stub(:value, link) do
        _, error = capture_io { snapshot.apply([ref], 'prepared') }
        assert_includes error, 'cannot use private snapshot directory'
      end
      assert_equal ['link'], Dir.children(dir)
    end
  end

  def test_empty_symbolic_target_is_not_a_symbolic_ref
    events = []
    runner = Object.new
    runner.define_singleton_method(:emit) { |name, *| events << name; 0 }
    [['oid', 'ref:'], ['ref:', 'oid']].each do |old, updated|
      events.clear
      ref = GitHooksExt::Ref.new(old, updated, 'HEAD')
      assert_equal 0, GitHooksExt::RefEvents.new(runner).process([ref], true)
      assert_equal ['head-updated'], events
    end
  end
end

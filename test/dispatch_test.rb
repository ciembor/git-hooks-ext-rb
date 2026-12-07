require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/git_hooks_ext'

class DispatchTest < Minitest::Test
  def test_verbose_dispatch_announces_only_matching_config_and_prefers_legacy
    runner = GitHooksExt::HookRunner.new
    Dir.mktmpdir do |dir|
      hook = File.join(dir, 'branch-created')
      runner.stub(:value, 'true') do
        runner.stub(:hook_path, hook) do
          runner.stub(:system, true) do
            config = "malformed\nhook.first.event tag-created\nhook.second.event branch-created\n"
            runner.stub(:capture, config) do
              runner.stub(:git, 25) do
                _, error = capture_io { assert_equal 25, runner.emit('branch-created', []) }
                assert_equal "[git-hooks-ext] branch-created ➠ second\n", error
              end
            end
          end
          File.write(hook, "#!/bin/sh\nexit 17\n")
          File.chmod(0755, hook)
          _, error = capture_io { assert_equal 17, runner.emit('branch-created', []) }
          assert_equal "[git-hooks-ext] branch-created ➠ branch-created\n", error
        end
      end
    end
  end

  def test_doctor_checks_both_bridge_keys_and_probes_backend_at_2_45
    doctor = GitHooksExt::Doctor.new
    reader = lambda do |*args|
      {['rev-parse', '--git-dir'] => '.git', ['--version'] => 'git version 2.45.0',
       ['rev-parse', '--show-ref-format'] => 'reftable',
       ['config', '--get', 'hook.git-hooks-ext.event'] => 'other',
       ['config', '--get', 'hook.git-hooks-ext.command'] => 'exec git-hooks-ext reference-transaction'}[args]
    end
    doctor.stub(:value, reader) do
      out, = capture_io { assert_equal 0, doctor.doctor }
      assert_match(/^Ref backend:\s+reftable$/, out)
      assert_match(/^Bridge installed:\s+no$/, out)
    end
  end

  def test_parser_ignores_unknown_fields_before_first_worktree
    trees = GitHooksExt::Worktrees.new
    trees.stub(:capture, "unknown\0worktree /a\0\0") do
      assert_equal ['/a'], trees.send(:worktrees).map { |tree| tree[:path] }
    end
  end
end

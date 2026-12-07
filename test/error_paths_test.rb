require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/git_hooks_ext'

class ErrorPathsTest < Minitest::Test
  def test_invalid_cli_arguments_do_not_change_configuration
    cli = GitHooksExt::CLI.new
    [%w[verbose], %w[verbose off extra], %w[verbose maybe], %w[add branch-created short]].each do |args|
      capture_io { assert_equal 2, cli.run(args) }
    end
    assert_equal 0, cli.run(%w[reference-transaction preparing])
  end

  def test_git_failures_propagate_during_configuration
    config = GitHooksExt::Configuration.new
    config.stub(:version, nil) { capture_io { assert_equal 1, config.install('--local', []) } }
    config.stub(:git, 23) do
      assert_equal 23, config.uninstall('--local', [])
      config.stub(:config, 'branch-created') { assert_equal 23, config.remove('--local', ['example']) }
    end
  end

  def test_install_from_path_and_global_uninstall_keep_legacy_bridge
    Dir.mktmpdir do |dir|
      config = GitHooksExt::Configuration.new
      original = $0
      begin
        $0 = 'git-hooks-ext'
        config.stub(:version, [2, 39, 3]) do
          config.stub(:hook_path, dir) { capture_io { assert_equal 0, config.install('--local', []) } }
        end
      ensure
        $0 = original
      end
      hook = File.join(dir, 'reference-transaction')
      assert_includes File.read(hook), "exec 'git-hooks-ext' reference-transaction"
      config.stub(:git, 0) do
        config.stub(:hook_path, hook) { assert_equal 0, config.uninstall('--global', []) }
      end
      assert File.exist?(hook)
    end
  end

  def test_head_semantic_hook_failure
    ref = GitHooksExt::Ref.new('oid', 'ref:target', 'HEAD')
    runner = Object.new
    def runner.emit(event, *, **); event == 'head-attached' ? 23 : 0; end
    assert_equal 23, GitHooksExt::RefEvents.new(runner).process([ref], false)
  end

  def test_snapshot_rejects_mismatched_last_record_before_touching_first_ref
    Dir.mktmpdir do |directory|
      refs = %w[first second].map { |name| GitHooksExt::Ref.new('0'*40, '1'*40, name) }
      snapshot = GitHooksExt::Snapshot.new
      snapshot.stub(:value, directory) do
        snapshot.stub(:ref_value, '2'*40) do
          2.times { snapshot.apply(refs, 'prepared') }
        end
        path = Dir[File.join(directory, '*')].fetch(0)
        File.write(path, File.read(path).sub('second', 'different'))
        snapshot.apply(refs, 'committed')
        assert_equal ['0'*40, '0'*40], refs.map(&:old)
        assert_empty Dir.children(directory)
      end
    end
  end

  def test_failed_or_empty_ref_lookup_is_distinct_from_missing_ref
    snapshot = GitHooksExt::Snapshot.new
    snapshot.stub(:value, nil) do
      {0 => nil, 1 => '-', 128 => nil}.each do |code, expected|
        _, status = Open3.capture2('sh', '-c', "exit #{code}")
        Open3.stub(:capture2, ['', status]) do
          actual = snapshot.send(:ref_value, 'refs/heads/topic')
          expected ? assert_equal(expected, actual) : assert_nil(actual)
        end
      end
    end
  end
end

class SnapshotPhaseTest < Minitest::Test
  def test_unknown_phase_preserves_prepared_snapshot
    Dir.mktmpdir do |dir|
      snapshot = GitHooksExt::Snapshot.new
      ref = GitHooksExt::Ref.new('0'*40, '1'*40, 'refs/heads/topic')
      snapshot.stub(:value, dir) do
        snapshot.stub(:ref_value, '2'*40) { snapshot.apply([ref], 'prepared') }
        path = Dir[File.join(dir, '*')].fetch(0)
        expected = File.binread(path)
        snapshot.apply([ref], 'preparing')
        assert_equal expected, File.binread(path)
      end
    end
  end
end

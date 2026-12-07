require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/git_hooks_ext'

class SnapshotTest < Minitest::Test
  ZERO = '0' * 40
  OLD = 'a' * 40
  NEW = 'b' * 40

  def setup
    @snapshot = GitHooksExt::Snapshot.new
  end

  def test_prepared_filename_matches_the_c_bridge
    refs = [
      GitHooksExt::Ref.new(ZERO, NEW, 'refs/heads/topic'),
      GitHooksExt::Ref.new(OLD, 'ref:refs/heads/topic', 'worktrees/w/HEAD')
    ]
    Dir.mktmpdir do |dir|
      @snapshot.stub(:value, dir) do
        @snapshot.stub(:ref_value, nil) { @snapshot.apply(refs, 'prepared') }
      end
      assert_equal ["#{Process.ppid}-3b12d238eedc9cd9"], Dir.children(dir)
    end
  end

  def test_restore_requires_valid_record_and_removes_consumed_file
    ref = GitHooksExt::Ref.new(ZERO, NEW, 'refs/tags/one')
    header = "#{ZERO} #{NEW} refs/tags/one\n"
    {
      header + OLD + "\n" => OLD,
      header + "ref:refs/heads/topic\n" => 'ref:refs/heads/topic',
      header + "bad\n" => ZERO,
      header + OLD => ZERO,
      header + "ref:bad\0value\n" => ZERO,
      header + OLD + "\nextra\n" => ZERO,
      "other\n#{OLD}\n" => ZERO
    }.each do |data, expected|
      Dir.mktmpdir do |dir|
        path = File.join(dir, 'snapshot')
        File.binwrite(path, data)
        ref.old = ZERO
        @snapshot.send(:restore, path, [ref])
        assert_equal expected, ref.old, data.inspect
        refute File.exist?(path)
      end
    end
  end

  def test_deleted_ref_must_be_confirmed_missing
    [nil, OLD, '-'].each do |current|
      ref = GitHooksExt::Ref.new(ZERO, ZERO, 'refs/heads/topic')
      Dir.mktmpdir do |dir|
        path = File.join(dir, 'snapshot')
        File.write(path, "#{ZERO} #{ZERO} #{ref.name}\n#{OLD}\n")
        @snapshot.stub(:ref_value, current) { @snapshot.send(:restore, path, [ref]) }
        assert_equal(current == '-' ? OLD : ZERO, ref.old)
      end
    end
  end

  def test_partial_snapshot_is_removed_on_write_failure
    Dir.mktmpdir do |dir|
      ref = GitHooksExt::Ref.new(ZERO, NEW, 'topic')
      path = File.join(dir, 'snapshot')
      real_open = File.method(:open)
      fail_write = lambda do |*args, &block|
        real_open.call(*args) do |file|
          file.stub(:puts, ->(*) { raise Errno::ENOSPC }) { block.call(file) }
        end
      end
      @snapshot.stub(:ref_value, OLD) do
        File.stub(:open, fail_write) do
          assert_raises(Errno::ENOSPC) { @snapshot.send(:write_snapshot, path, [ref]) }
        end
      end
      refute File.exist?(path)
    end
  end

  def test_repeated_prepare_replaces_stale_snapshot_and_abort_discards_it
    Dir.mktmpdir do |dir|
      ref = GitHooksExt::Ref.new(ZERO, NEW, 'topic')
      @snapshot.stub(:value, dir) do
        [OLD, NEW].each do |oid|
          @snapshot.stub(:ref_value, oid) { @snapshot.apply([ref], 'prepared') }
          path = Dir[File.join(dir, '*')].fetch(0)
          assert_equal "#{ZERO} #{NEW} topic\n#{oid}\n", File.read(path)
          assert_equal 0600, File.stat(path).mode & 0777
        end
        @snapshot.apply([ref], 'aborted')
        assert_empty Dir.children(dir)
      end
    end
  end

  def test_rejects_directory_owned_by_another_user_or_accessible_to_group
    Dir.mktmpdir do |dir|
      stat = File.stat(dir)
      stat.stub(:uid, Process.uid + 1) do
        File.stub(:lstat, stat) { refute @snapshot.send(:private_directory?, dir) }
      end
      File.chmod(0750, dir)
      refute @snapshot.send(:private_directory?, dir)
    end
  end
end

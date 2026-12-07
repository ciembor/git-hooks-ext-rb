require 'minitest/autorun'
require_relative '../lib/git_hooks_ext'

class RefsTest < Minitest::Test
  def ref(name)
    GitHooksExt::Ref.new('0' * 40, '1' * 40, name)
  end

  def test_classifies_worktree_aliases_and_remote_head
    assert_equal ['head', 'HEAD'], [ref('worktrees/feature/HEAD').kind, ref('worktrees/feature/HEAD').short]
    assert_equal ['bisect-ref', 'good'], [ref('main-worktree/refs/bisect/good').kind, ref('main-worktree/refs/bisect/good').short]
    assert_equal 'remote-head', ref('refs/remotes/origin/HEAD').kind
    assert_equal 'remote-branch', ref('refs/remotes/origin/topic/HEAD').kind
    assert_equal 'ref', ref('refs/remotes/origin').kind
  end

  def test_transaction_preserves_ref_bytes_and_only_resolves_one_worktree_prefix
    name = 'main-worktree/worktrees/x/HEAD'
    input = "a b refs/heads/x\xff\na b #{name}\n".b
    expected = "branch-updated x\xff refs/heads/x\xff a b\nroot-ref-updated #{name} #{name} a b\n".b
    out, err, status = Open3.capture3(File.expand_path('../bin/git-hooks-ext', __dir__),
                                      'reference-transaction', 'committed', '--dry-run',
                                      stdin_data: input, binmode: true)
    assert status.success?, err
    assert_equal expected, out
  end

  def test_zero_object_id_lengths
    assert GitHooksExt::Ref.zero?('0' * 40)
    assert GitHooksExt::Ref.zero?('0' * 64)
    refute GitHooksExt::Ref.zero?('0' * 39)
  end

  def test_shell_arguments_round_trip
    args = ['', "a'b", '$(false)', 'with spaces']
    command = args.map { |arg| GitHooksExt::CLI.new.quote(arg) }.join(' ')
    out, status = Open3.capture2('/bin/sh', '-c', "printf '%s\\0' #{command}")
    assert status.success?
    assert_equal args, out.split("\0", -1)[0...-1]
  end
end

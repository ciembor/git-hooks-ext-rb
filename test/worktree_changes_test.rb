require 'minitest/autorun'
require_relative '../lib/git_hooks_ext'

class WorktreeChangesTest < Minitest::Test
  def test_lock_diff_matches_paths_and_ignores_missing_or_unchanged_trees
    a = {path: '/a', locked: true, reason: 'repairs'}
    b = {path: '/b', locked: false, reason: ''}
    c = {path: '/c', locked: false, reason: ''}
    after = [b.merge(locked: true, reason: 'travel'), a.merge(locked: false, reason: '')]
    changes = GitHooksExt::Worktrees.new.send(:changes, 'unlock', [a,b,c], after)
    assert_equal [['worktree-unlocked', ['/a', 'repairs']], ['worktree-locked', ['/b', 'travel']]], changes
  end
end

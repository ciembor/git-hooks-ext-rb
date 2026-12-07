module GitHooksExt
  class Worktrees < Command
    class InvalidList < StandardError; end

    def worktree(args)
      if args.empty?
        warn 'usage: git-hooks-ext worktree <command> [args...]'
        return 2
      end
      op = args.first
      return git('worktree', *args) unless %w[add remove move lock unlock prune repair].include?(op)

      before = worktrees
      return error('failed to list worktrees') unless before

      status = git('worktree', *args)
      return status unless status == 0

      after = worktrees
      return error('failed to list worktrees') unless after

      runner = HookRunner.new
      changes(op, before, after).each do |event, arguments|
        status = runner.emit(event, arguments)
        return status unless status.zero?
      end
      0
    rescue InvalidList
      error('invalid worktree list output')
    end

    private

    def changes(operation, before, after)
      old_paths = before.map { |tree| tree[:path] }
      new_paths = after.map { |tree| tree[:path] }
      added = after.reject { |tree| old_paths.include?(tree[:path]) }
      removed = before.reject { |tree| new_paths.include?(tree[:path]) }

      case operation
      when 'add'
        added.flat_map do |tree|
          events = [['worktree-created', entry(tree)]]
          events << ['worktree-locked', tree.values_at(:path, :reason)] if tree[:locked]
          events
        end
      when 'remove', 'prune'
        event = operation == 'remove' ? 'worktree-removed' : 'worktree-pruned'
        removed.map { |tree| [event, entry(tree)] }
      when 'lock', 'unlock'
        lock_changes(before, after)
      else # move or repair
        path_changes(operation, removed, added)
      end
    end

    def entry(tree)
      tree.values_at(:path, :head, :branch)
    end

    def lock_changes(before, after)
      before.each_with_object([]) do |old, events|
        tree = after.find { |candidate| candidate[:path] == old[:path] }
        next unless tree && tree[:locked] != old[:locked]

        if tree[:locked]
          events << ['worktree-locked', tree.values_at(:path, :reason)]
        else
          events << ['worktree-unlocked', old.values_at(:path, :reason)]
        end
      end
    end

    def path_changes(operation, removed, added)
      removed.each_with_object([]) do |old, events|
        tree = added.find { |candidate| candidate.values_at(:head, :branch) == old.values_at(:head, :branch) }
        next unless tree

        added.delete(tree)
        if operation == 'move'
          events << ['worktree-moved', [old[:path]] + entry(tree)]
        else
          events << ['worktree-repaired', entry(tree)]
        end
      end
    end

    def worktrees
      out = capture('git', 'worktree', 'list', '--porcelain', '-z')
      return unless out
      raise InvalidList unless out.empty? || out.end_with?("\0")

      items = []
      defaults = { head: '', branch: '', locked: false, reason: '' }
      current = defaults.dup
      out.split("\0", -1).each do |token|
        if token.empty?
          next unless current[:path]

          items << current
          current = defaults.dup
          next
        end

        field, _, value = token.partition(' ')
        case field
        when 'worktree'
          next if token == 'worktree'
          raise InvalidList if current[:path] || value.empty?

          current[:path] = value
        when 'HEAD', 'branch'
          current[field == 'HEAD' ? :head : :branch] = value unless value.empty?
        when 'locked'
          next if token == 'locked '

          current[:locked] = true
          current[:reason] = value
        end
      end
      items
    end
  end
end

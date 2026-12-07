module GitHooksExt
  class Ref
    PREFIXES = {
      'refs/heads/' => 'branch',
      'refs/remotes/' => 'remote-branch',
      'refs/tags/' => 'tag',
      'refs/notes/' => 'note',
      'refs/replace/' => 'replace',
      'refs/prefetch/' => 'prefetch',
      'refs/bisect/' => 'bisect-ref',
      'refs/rewritten/' => 'rewritten-ref',
      'refs/worktree/' => 'worktree-ref'
    }.freeze

    attr_accessor :old, :new_value
    attr_reader :name, :kind, :short

    def initialize(old, new_value, name)
      @old, @new_value, @name = old, new_value, name
      @kind, @short = classify(worktree_ref(name))
    end

    def self.zero?(v)
      v.match?(/\A(?:0{40}|0{64})\z/)
    end

    def action
      return 'created' if Ref.zero?(@old) && !Ref.zero?(@new_value)
      return 'deleted' if !Ref.zero?(@old) && Ref.zero?(@new_value)

      'updated'
    end

    def args
      [@short, @name, @old, @new_value]
    end

    private

    def worktree_ref(name)
      candidate = name.sub(%r{\A(?:main-worktree|worktrees/[^/]+)/}, '')
      return candidate if candidate.match?(/\A[A-Z_-]+\z/)
      return candidate if candidate.start_with?('refs/worktree/', 'refs/bisect/', 'refs/rewritten/')

      name
    end

    def classify(name)
      return ['head', name] if name == 'HEAD'
      return ['stash', 'stash'] if name == 'refs/stash'
      return ['other', name] if name == @name && %w[FETCH_HEAD MERGE_HEAD].include?(name)

      PREFIXES.each do |prefix, kind|
        next unless name.start_with?(prefix)

        short = name.delete_prefix(prefix)
        return [kind, short] unless kind == 'remote-branch'

        _, slash, branch = short.partition('/')
        break if slash.empty?

        return [branch == 'HEAD' ? 'remote-head' : kind, short]
      end

      return ['ref', name.delete_prefix('refs/')] if name.start_with?('refs/')

      ['root-ref', name]
    end
  end

  class RefEvents
    RENAMABLE = %w[branch remote-branch tag note].freeze

    def initialize(runner)
      @runner = runner
    end

    def process(refs, dry)
      consumed = []
      refs.each do |old|
        next unless RENAMABLE.include?(old.kind) && old.action == 'deleted' && old.old != old.new_value

        same = refs.reject { |r| consumed.include?(r) || r.kind != old.kind }
        next if same.any? { |r| r != old && r.action == 'deleted' && r.old == old.old }

        targets = same.select { |r| r.action == 'created' && r.new_value == old.old }
        next unless targets.length == 1

        target = targets.first
        consumed.concat([old, target])
        status = @runner.emit("#{old.kind}-renamed", [old.short, target.short, old.name, target.name, target.new_value],
                           dry)
        return status unless status == 0
      end
      refs.each do |ref|
        next if consumed.include?(ref) || ref.old == ref.new_value || ref.kind == 'other'

        status = @runner.emit("#{ref.kind}-#{ref.kind == 'head' ? 'updated' : ref.action}", ref.args, dry)
        return status unless status == 0
        next unless ref.kind == 'head'

        old_sym = ref.old.start_with?('ref:') && ref.old.length > 4
        new_sym = ref.new_value.start_with?('ref:') && ref.new_value.length > 4
        event = if !old_sym && !Ref.zero?(ref.old) && new_sym then 'head-attached'
                elsif old_sym && !new_sym && !Ref.zero?(ref.new_value) then 'head-detached'
                elsif old_sym && new_sym then 'head-switched'
                end
        if event
          status = @runner.emit(event, ref.args, dry)
          return status unless status == 0
        end
      end
      0
    end
  end
end

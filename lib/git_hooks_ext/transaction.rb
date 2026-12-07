module GitHooksExt
  class Transaction < Command
    def reference(args)
      return usage if args.empty? || args.drop(1).any? { |a| a != '--dry-run' }

      state = args.first
      dry = args.include?('--dry-run')
      return 0 unless %w[prepared committed aborted].include?(state)

      refs = []
      STDIN.each_line do |line|
        line = line.b.delete_suffix("\n")
        m = line.match(/\A([^ \t\r\x00]+) ([^ \t\r\x00]+) ([^ \t\r\x00]+)\z/)
        return error('invalid reference-transaction input') unless m

        refs << Ref.new(m[1], m[2], m[3])
      end
      Snapshot.new.apply(refs, state) unless dry
      state == 'committed' ? RefEvents.new(HookRunner.new).process(refs, dry) : 0
    end
  end
end

module GitHooksExt
  class CLI < Command
    SCOPES = %w[--local --global --system].freeze
    CONFIG_COMMANDS = %w[install uninstall add list show remove verbose].freeze

    def run(argv)
      command, *args = argv
      case command
      when '--version', 'events'
        return usage unless args.empty?

        puts(command == 'events' ? EVENTS : "git-hooks-ext #{VERSION}")
        0
      when 'reference-transaction'
        Transaction.new.reference(args)
      when 'worktree'
        Worktrees.new.worktree(args)
      when 'doctor'
        return usage unless args.empty?

        Doctor.new.doctor
      when *CONFIG_COMMANDS
        Configuration.new.public_send(command, scope(args), args)
      else
        usage
      end
    rescue SystemCallError => e
      error(e.message)
    end

    private

    def scope(args)
      SCOPES.include?(args.first) ? args.shift : '--local'
    end
  end
end

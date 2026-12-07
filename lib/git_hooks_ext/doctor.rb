module GitHooksExt
  class Doctor < Command
    def doctor
      return error('doctor must be run inside a Git repository') unless value('rev-parse', '--git-dir')

      v = version
      return error('failed to determine the Git version') unless v

      version_string = value('--version').sub('git version ', '')
      backend = (v <=> [2, 45, 0]) >= 0 ? value('rev-parse', '--show-ref-format') : 'files'
      path = hook_path('reference-transaction')
      legacy = path ? (File.executable?(path) ? 'yes' : 'no') : 'unknown'
      bridge = bridge_status(legacy)
      puts "Git version:              #{version_string}"
      puts "Ref backend:              #{backend || 'unknown'}"
      puts "Config-based hooks:       #{config_supported? ? 'supported' : 'not supported'}"
      puts "Bridge installed:         #{bridge}"
      puts "Legacy bridge:            #{legacy}"
      puts
      EVENTS.each { |event| printf "%-25s %s\n", event, event_status(event, v) }
      0
    end

    private

    def bridge_status(legacy)
      event = value('config', '--get', 'hook.git-hooks-ext.event')
      command = value('config', '--get', 'hook.git-hooks-ext.command')
      commands = ['git-hooks-ext reference-transaction', 'exec git-hooks-ext reference-transaction']
      return 'yes (config-based)' if event == 'reference-transaction' && commands.include?(command)

      legacy == 'yes' ? 'yes (legacy)' : 'no'
    end

    def event_status(event, installed)
      return 'affected by Git bug' if event == 'branch-renamed'

      required = minimum_version(event)
      return 'supported' if (installed <=> required) >= 0

      parts = required.last.zero? ? required.first(2) : required
      "requires Git #{parts.join('.')}+"
    end

    def minimum_version(event)
      return [2, 28, 0] if %w[head-detached head-updated].include?(event)
      return [2, 55, 0] if event == 'remote-branch-renamed'
      return [2, 54, 0] if event.start_with?('remote-head-', 'head-', 'root-ref-')
      return [2, 32, 0] if event.start_with?('prefetch-')
      return [2, 39, 3] if event.start_with?('worktree-') && !event.start_with?('worktree-ref-')

      [2, 28, 0]
    end
  end
end

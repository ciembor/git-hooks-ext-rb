module GitHooksExt
  class Configuration < Command
    def install(scope, args)
      return usage unless args.empty?
      return error('failed to determine the Git version') unless version
      return set_hook(scope, 'git-hooks-ext', 'reference-transaction',
                      'exec git-hooks-ext reference-transaction') if config_supported?
      return error("#{scope} is unavailable with legacy Git hooks", 2) unless scope == '--local'

      dir = hook_path
      return error('failed to resolve hooks path') unless dir

      begin
        Dir.mkdir(dir) unless File.exist?(dir)
      rescue SystemCallError => e
        warn "#{dir}: #{e.message}"
        return 1
      end
      program = installed_program
      File.write(File.join(dir, 'reference-transaction'),
                 "#!/bin/sh\n# git-hooks-ext legacy bridge\nexec #{quote(program)} reference-transaction \"$@\"\n")
      File.chmod(0755, File.join(dir, 'reference-transaction'))
      warn "git-hooks-ext: legacy hook bridge installed. After upgrading to Git 2.54 or later, remove this reference-transaction hook and run 'git-hooks-ext install' again."
      0
    end

    def uninstall(scope, args)
      return usage unless args.empty?

      status = unset(scope, 'git-hooks-ext', 'event')
      status = unset(scope, 'git-hooks-ext', 'command') if status == 0
      if status == 0 && scope == '--local'
        path = hook_path('reference-transaction')
        return error('failed to resolve hooks path') unless path

        if File.file?(path)
          marker = File.open(path) { |file| file.gets; file.gets }
          File.unlink(path) if marker == "# git-hooks-ext legacy bridge\n"
        end
      end
      status
    end

    def add(scope, args)
      return usage if args.length < 3

      event, name, *cmd = args
      unless EVENTS.include?(event)
        warn "git-hooks-ext: unknown event '#{event}'\nRun 'git-hooks-ext events' to list supported events."
        return 2
      end
      set_hook(scope, name, event, cmd.map { |s| quote(s) }.join(' '))
    end

    def verbose(scope, args)
      return usage unless args.length == 1 && %w[on off].include?(args[0])

      git('config', scope, 'git-hooks-ext.verbose', args[0] == 'on' ? 'true' : 'false')
    end

    def list(scope, args)
      return usage unless args.empty?

      out, status = Open3.capture2('git', 'config', scope, '--get-regexp', '^hook\..*\.event$', binmode: true)
      return error('failed to read hook configuration') unless [0, 1].include?(status.exitstatus)

      header
      out.each_line do |line|
        m = line.chomp.match(/\Ahook\.(.+)\.event (.*)\z/)
        next unless m && m[1] != 'git-hooks-ext'

        print_hook(scope, m[1], m[2])
      end
      0
    end

    def show(scope, args)
      return usage unless args.length == 1

      name = args.first
      return error("use 'git-hooks-ext doctor' to inspect the bridge", 2) if name == 'git-hooks-ext'

      event = config(scope, name, 'event')
      return missing_hook(name, scope) unless event

      header
      print_hook(scope, name, event)
      0
    end

    def remove(scope, args)
      return usage unless args.length == 1

      name = args.first
      return error("use 'git-hooks-ext uninstall' to remove the bridge", 2) if name == 'git-hooks-ext'
      return missing_hook(name, scope) unless config(scope, name, 'event') || config(scope, name, 'command')

      status = unset(scope, name, 'event')
      return status unless status.zero?

      unset(scope, name, 'command')
    end

    private

    def installed_program
      return 'git-hooks-ext' unless $0.include?('/')

      File.realpath($0)
    rescue SystemCallError
      $0
    end

    def missing_hook(name, scope)
      error("hook '#{name}' is not configured in #{scope}")
    end

    def config(scope, name, field)
      value('config', scope, '--get', "hook.#{name}.#{field}")
    end

    def set_hook(scope, name, event, cmd)
      status = git('config', scope, "hook.#{name}.event", event)
      status == 0 ? git('config', scope, "hook.#{name}.command", cmd) : status
    end

    def unset(scope, name, field)
      status = git('config', scope, '--unset-all', "hook.#{name}.#{field}")
      status == 5 ? 0 : status
    end

    def header
      printf "%-20s %-18s %s\n", 'NAME', 'EVENT', 'COMMAND'
    end

    def print_hook(scope, name, event)
      printf "%-20s %-18s %s\n", name, event, config(scope, name, 'command') || '<missing command>'
    end
  end
end

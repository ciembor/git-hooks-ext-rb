module GitHooksExt
  class HookRunner < Command
    def emit(event, args, dry = false)
      if dry
        puts ([event] + args).join(' ')
        return 0
      end
      verbose = value('config', '--bool', '--get', 'git-hooks-ext.verbose') == 'true'
      path = hook_path(event)
      if path && File.executable?(path) && !File.directory?(path)
        warn "[git-hooks-ext] #{event} ➠ #{event}" if verbose
        system(path, *args)
        return child_status($?)
      end
      return 0 unless system('git', 'hook', 'run', '--allow-unknown-hook-name', '--ignore-missing',
                             'git-hooks-ext-probe', '--', out: File::NULL, err: File::NULL)

      if verbose
        out = capture('git', 'config', '--get-regexp', '^hook\..*\.event$') || ''
        out.each_line do |line|
          m = line.chomp.match(/\Ahook\.(.+)\.event (.*)\z/)
          warn "[git-hooks-ext] #{event} ➠ #{m[1]}" if m && m[2] == event
        end
      end
      git('hook', 'run', '--allow-unknown-hook-name', '--ignore-missing', event, '--', *args)
    end
  end
end

module GitHooksExt
  class Command
    EVENTS = %w[
      branch-created branch-deleted branch-updated branch-renamed
      remote-branch-created remote-branch-deleted remote-branch-updated remote-branch-renamed
      remote-head-created remote-head-deleted remote-head-updated
      tag-created tag-deleted tag-updated tag-renamed
      stash-created stash-deleted stash-updated
      note-created note-deleted note-updated note-renamed
      replace-created replace-deleted replace-updated
      prefetch-created prefetch-deleted prefetch-updated
      bisect-ref-created bisect-ref-deleted bisect-ref-updated
      rewritten-ref-created rewritten-ref-deleted rewritten-ref-updated
      worktree-ref-created worktree-ref-deleted worktree-ref-updated
      head-updated head-attached head-detached head-switched
      root-ref-created root-ref-deleted root-ref-updated
      ref-created ref-deleted ref-updated
      worktree-created worktree-removed worktree-moved worktree-locked worktree-unlocked worktree-pruned worktree-repaired
    ].freeze

    USAGE = <<~TEXT.freeze
      usage: git-hooks-ext reference-transaction <state> [--dry-run]
             git-hooks-ext install [--local|--global|--system]
             git-hooks-ext uninstall [--local|--global|--system]
             git-hooks-ext doctor
             git-hooks-ext add [--local|--global|--system] <event> <name> <command> [args...]
             git-hooks-ext list [--local|--global|--system]
             git-hooks-ext show [--local|--global|--system] <name>
             git-hooks-ext remove [--local|--global|--system] <name>
             git-hooks-ext verbose [--local|--global|--system] <on|off>
             git-hooks-ext worktree <command> [args...]
             git-hooks-ext events
             git-hooks-ext --version
    TEXT

    def usage
      warn USAGE
      2
    end

    def error(message, status = 1)
      warn "git-hooks-ext: #{message}"
      status
    end

    def capture(*cmd, **options)
      out, status = Open3.capture2(*cmd, binmode: true, **options)
      status.success? ? out : nil
    rescue Errno::ENOENT
      nil
    end

    def child_status(status)
      return 1 unless status
      return status.exitstatus if status.exited?

      if status.signaled?
        warn "git-hooks-ext: git hook run killed by signal #{status.termsig}"
        return 128 + status.termsig
      end
      1
    end

    def git(*args)
      run_program('git', *args)
    end

    def run_program(program, *args)
      pid = Process.spawn([program, program], *args)
      child_status(Process.wait2(pid).last)
    rescue SystemCallError => e
      warn "#{program}: #{e.class.new.message}"
      1
    end

    def value(*args, **options)
      out = capture('git', *args, **options)
      out&.lines&.first&.delete_suffix("\n")
    end

    def quote(s)
      "'" + s.gsub("'", "'\\\\''") + "'"
    end

    def version
      v = value('--version')
      m = v && v.match(/\Agit version (\d+)\.(\d+)(?:\.(\d+))?/)
      m && [m[1].to_i, m[2].to_i, m[3].to_i]
    end

    def config_supported?
      v = version
      v && (v <=> [2, 54, 0]) >= 0
    end

    def hook_path(name = nil)
      dir = value('rev-parse', '--git-path', 'hooks')
      dir && (name ? File.join(dir, name) : dir)
    end
  end
end

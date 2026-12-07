module GitHooksExt
  class Snapshot < Command
    FNV_OFFSET = 0xcbf2_9ce4_8422_2325
    FNV_PRIME = 0x100_0000_01b3
    UINT64_MASK = (1 << 64) - 1

    def apply(refs, state)
      return unless refs.any? { |ref| Ref.zero?(ref.old) }

      directory = value('rev-parse', '--git-path', 'git-hooks-ext-state', err: File::NULL)
      return unless directory
      return error("cannot use private snapshot directory #{directory}") unless private_directory?(directory)

      path = File.join(directory, format('%d-%016x', Process.ppid, transaction_hash(refs)))
      case state
      when 'prepared' then write_snapshot(path, refs)
      when 'committed' then restore(path, refs)
      when 'aborted' then File.unlink(path) if File.exist?(path)
      end
    rescue SystemCallError => e
      warn "git-hooks-ext: snapshot: #{e.message}"
    end

    private

    def private_directory?(path)
      begin
        Dir.mkdir(path, 0700)
      rescue Errno::EEXIST
        # Another transaction may already have created the directory.
      end
      stat = File.lstat(path)
      stat.directory? && stat.uid == Process.uid && (stat.mode & 0077).zero?
    end

    # The C bridge uses FNV-1a on NUL-terminated fields to identify a transaction.
    def transaction_hash(refs)
      hash = FNV_OFFSET
      refs.each do |ref|
        record = "#{ref.old}\0#{ref.new_value}\0#{ref.name}\0"
        record.each_byte { |byte| hash = ((hash ^ byte) * FNV_PRIME) & UINT64_MASK }
      end
      hash
    end

    def record(ref)
      "#{ref.old} #{ref.new_value} #{ref.name}\n"
    end

    def write_snapshot(path, refs)
      File.unlink(path) if File.exist?(path) || File.symlink?(path)
      created = false
      File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0600) do |file|
        created = true
        refs.each do |ref|
          previous = ref_value(ref.name) if Ref.zero?(ref.old)
          file.write(record(ref))
          file.puts(previous || '-')
        end
      end
    rescue SystemCallError
      File.unlink(path) if created
      raise
    end

    def restore(path, refs)
      lines = File.open(path, 'rb') do |file|
        File.unlink(path)
        file.readlines
      end
      return if lines.any? { |line| line.include?("\0") }
      return unless lines.size == refs.size * 2

      pairs = lines.each_slice(2).zip(refs)
      return unless pairs.all? { |(header, old), ref| header == record(ref) && old.end_with?("\n") }

      pairs.each do |(_, old), ref|
        previous = old.delete_suffix("\n")
        next unless Ref.zero?(ref.old)
        next unless previous.match?(/\A[0-9a-f]{40}(?:[0-9a-f]{24})?\z/) || previous.match?(/\Aref:.+/)
        next if Ref.zero?(ref.new_value) && ref_value(ref.name) != '-'

        ref.old = previous
      end
    rescue Errno::ENOENT
      # Git may commit a transaction for which no snapshot was captured.
    end

    def ref_value(name)
      v = value('symbolic-ref', '--quiet', '--no-recurse', '--', name, err: File::NULL)
      return "ref:#{v}" if v

      output, status = Open3.capture2('git', 'rev-parse', '--verify', '--quiet', '--end-of-options', name)
      return '-' if status.exitstatus == 1

      output.lines.first&.delete_suffix("\n") if status.success?
    end
  end
end

namespace :miga do
  desc 'Remove empty upload stubs, empty upload directories, and stale ' \
       'CarrierWave cache files under public/uploads'
  task clean_uploads: :environment do
    # Anything touched more recently than this may belong to an upload in
    # flight, so leave it alone
    min_age = 10 * 60
    cutoff  = Time.now - min_age
    root    = Rails.root.join('public', 'uploads').to_s

    unless Dir.exist?(root)
      puts "Nothing to do: #{root} does not exist"
      next
    end

    # Directory mtimes are read before deleting anything, because removing
    # an entry updates the mtime of its parent directory
    dir_mtimes =
      Dir.glob(File.join(root, '**', '*'), File::FNM_DOTMATCH)
         .select { |d| File.directory?(d) && !File.symlink?(d) }
         .reject { |d| %w[. ..].include?(File.basename(d)) }
         .to_h { |d| [d, File.mtime(d)] }

    # 1. CarrierWave cache (public/uploads/tmp): forms that failed validation
    #    leave their files there. Use the same age limit instead of 0 so that
    #    uploads being processed right now are not removed
    cache_dirs = -> { Dir.glob(File.join(root, 'tmp', '*')).size }
    before = cache_dirs.call
    begin
      CarrierWave.clean_cached_files!(min_age)
    rescue StandardError => e
      warn "Could not clean the CarrierWave cache: #{e.message}"
    end
    puts "Cache entries removed: #{before - cache_dirs.call}"

    # 2. Zero-byte files (stubs left by the old truncate-on-import behaviour)
    files = 0
    Dir.glob(File.join(root, '**', '*'), File::FNM_DOTMATCH).each do |f|
      next unless File.file?(f) && !File.symlink?(f)
      next unless File.zero?(f) && File.mtime(f) < cutoff

      File.delete(f)
      files += 1
    rescue SystemCallError => e
      warn "Could not delete #{f}: #{e.message}"
    end
    puts "Empty files removed: #{files}"

    # 3. Empty directories, deepest first so parents can become empty too.
    #    Never remove the root itself
    dirs = 0
    dir_mtimes.keys.sort_by { |d| -d.count('/') }.each do |d|
      next unless dir_mtimes[d] < cutoff && Dir.exist?(d) && Dir.empty?(d)

      Dir.rmdir(d)
      dirs += 1
    rescue SystemCallError => e
      # e.g., a file was written in the meantime: just leave it
      warn "Could not remove #{d}: #{e.message}"
    end
    puts "Empty directories removed: #{dirs}"
  end
end

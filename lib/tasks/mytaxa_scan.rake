namespace :miga do
  desc 'Re-queue query datasets with a MyTaxa scan requested but never ' \
       'processed (dry run unless APPLY=1)'
  task rekick_mytaxa_scans: :environment do
    apply = ENV['APPLY'] == '1'
    puts apply ? 'Applying changes' : 'Dry run (set APPLY=1 to apply changes)'
    counts = Hash.new(0)

    QueryDataset.unscoped.where(complete: false).find_each do |qd|
      label = "#{qd.user&.query_project_path || '(no project)'}\t" \
              "#{qd.name}\t#{qd.acc || '-'}"

      # Do not let QueryDataset#query_project_miga create missing projects
      path = qd.user&.query_project_path
      unless path && MiGA::Project.exist?(path)
        puts "SKIP\t#{label}\tMiGA project not found"
        counts[:skipped] += 1
        next
      end

      ds = qd.miga
      if ds.nil?
        puts "SKIP\t#{label}\tMiGA dataset not found"
        counts[:skipped] += 1
        next
      end
      next unless qd.mytaxa_scan_stuck?

      status = ds.metadata[:status] || 'unset'
      status += " (#{ds.metadata[:warn]})" if qd.inactive_by_errors?
      if apply
        qd.run_mytaxa_scan!
        puts "KICKED\t#{label}\t#{status} -> #{ds.metadata[:status]}"
      else
        puts "STUCK\t#{label}\t#{status}"
      end
      counts[:stuck] += 1
    rescue StandardError => e
      puts "SKIP\t#{label}\t#{e.class}: #{e.message}"
      counts[:skipped] += 1
    end

    puts "Stuck datasets: #{counts[:stuck]}" \
         "#{apply ? ' (re-queued)' : ''}; skipped: #{counts[:skipped]}"
  end
end

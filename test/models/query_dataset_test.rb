require 'test_helper'

class QueryDatasetTest < ActiveSupport::TestCase
  def setup
    @src = Tempfile.new(['reads', '.fastq'])
    @src.write("@r1\nACGT\n+\nIIII\n")
    @src.flush
  end

  def teardown
    @src.close!
  end

  # A new (unsaved) QueryDataset with an uploaded file in the CarrierWave
  # cache, and fake MiGA collaborators. +import_error+ is what the project
  # returns from +create_miga_dataset+ (an error makes the method raise)
  def query_dataset_with_upload(import_error: nil)
    qd = QueryDataset.new(name: 'qd_cleanup', input_type: 'raw_reads')
    qd.input_file = File.open(@src.path)

    miga = Object.new
    miga.define_singleton_method(:dataset) { |_name| nil }
    miga.define_singleton_method(:load) { true }
    qd.define_singleton_method(:query_project_miga) { miga }

    project = Object.new
    imported = []
    project.define_singleton_method(:create_miga_dataset) do |_par, f1, _f2|
      imported << File.read(f1)
      import_error
    end
    qd.define_singleton_method(:project) { project }

    [qd, imported]
  end

  test 'create_miga_dataset removes the uploaded file and its directory' do
    qd, imported = query_dataset_with_upload
    path = qd.input_file.path
    assert File.exist?(path)

    qd.send(:create_miga_dataset)

    assert_equal [File.read(@src.path)], imported
    assert_not File.exist?(path)
    assert_not Dir.exist?(File.dirname(path))
  end

  test 'create_miga_dataset removes the uploaded file when import fails' do
    qd, _imported = query_dataset_with_upload(import_error: 'boom')
    path = qd.input_file.path

    err = assert_raises(RuntimeError) { qd.send(:create_miga_dataset) }

    assert_equal 'boom', err.message
    assert_not File.exist?(path)
    assert_not Dir.exist?(File.dirname(path))
  end

  # --- MyTaxa scan ---------------------------------------------------------

  # Stand-in for a registered MiGA result
  FakeResult = Struct.new(:task) do
    def recalculate?
      false
    end
  end

  # A real MiGA query dataset in a temporary project. Only result lookup is
  # faked: every preprocessing task has a result except those in +pending+,
  # so MiGA's own status and task-selection logic decide the status.
  def miga_dataset(type: :genome, pending: %i[mytaxa_scan])
    @miga_home = Dir.mktmpdir
    ENV['MIGA_HOME'] = @miga_home
    FileUtils.touch(File.join(@miga_home, '.miga_rc'))
    FileUtils.cp(
      Rails.root.join('test', 'daemon', 'daemon.json'),
      File.join(@miga_home, '.miga_daemon.json')
    )
    project = MiGA::Project.new(File.join(@miga_home, 'project'))
    ds = MiGA::Dataset.new(project, 'qd_mytaxa', false, type: type)
    done = MiGA::Dataset.PREPROCESSING_TASKS - pending
    lookup = ->(task) { done.include?(task.to_sym) ? FakeResult.new(task) : nil }
    ds.define_singleton_method(:add_result) { |task, *_args| lookup[task] }
    ds.define_singleton_method(:result) { |task| lookup[task] }
    ds.recalculate_status
    ds
  end

  # A saved QueryDataset whose MiGA dataset is +ds+
  def query_dataset_for(ds)
    qd = query_datasets(:one)
    qd.update_columns(complete: true, complete_new: true)
    qd.define_singleton_method(:miga) { ds }
    qd
  end

  def teardown_miga
    FileUtils.rm_rf(@miga_home) if @miga_home
    ENV['MIGA_HOME'] = nil
  end

  test 'run_mytaxa_scan! marks a complete dataset as incomplete' do
    ds = miga_dataset
    assert_equal 'complete', ds.metadata[:status]
    qd = query_dataset_for(ds)

    assert qd.run_mytaxa_scan!

    assert ds.metadata[:run_mytaxa_scan]
    assert_equal 'incomplete', ds.metadata[:status]
    assert_not qd.reload.complete
    assert_not qd.complete_new
  ensure
    teardown_miga
  end

  test 'run_mytaxa_scan! re-queues a flagged but unprocessed dataset' do
    ds = miga_dataset
    qd = query_dataset_for(ds)
    # State left by the old implementation: flagged, status unset
    ds.metadata[:run_mytaxa_scan] = true
    ds.metadata[:status] = nil
    ds.save
    assert qd.mytaxa_scan_stuck?

    assert qd.run_mytaxa_scan!
    assert_equal 'incomplete', ds.metadata[:status]
    assert_not qd.mytaxa_scan_stuck?

    # And again, e.g., after something marked it complete in the meantime
    ds.metadata[:status] = 'complete'
    ds.save
    assert qd.run_mytaxa_scan!
    assert_equal 'incomplete', ds.metadata[:status]
  ensure
    teardown_miga
  end

  test 'run_mytaxa_scan! does nothing for multi-organism datasets' do
    ds = miga_dataset(type: :metagenome)
    qd = query_dataset_for(ds)
    status = ds.metadata[:status]

    assert_not qd.run_mytaxa_scan!

    assert_nil ds.metadata[:run_mytaxa_scan]
    assert_equal status, ds.metadata[:status]
    assert qd.reload.complete
  ensure
    teardown_miga
  end

  test 'run_mytaxa_scan! does nothing when the scan already exists' do
    ds = miga_dataset(pending: [])
    qd = query_dataset_for(ds)

    assert_not qd.run_mytaxa_scan!

    assert_nil ds.metadata[:run_mytaxa_scan]
    assert_equal 'complete', ds.metadata[:status]
    assert qd.reload.complete
  ensure
    teardown_miga
  end

  test 'run_mytaxa_scan! reactivates datasets inactivated by errors' do
    ds = miga_dataset
    qd = query_dataset_for(ds)
    ds.metadata[:_try_mytaxa_scan] = 99
    ds.inactivate!('Too many errors in step mytaxa_scan')
    ds.recalculate_status
    assert qd.inactive_by_errors?

    assert qd.run_mytaxa_scan!

    assert ds.active?
    assert_nil ds.metadata[:warn]
    assert_nil ds.metadata[:_try_mytaxa_scan]
    assert_equal 'incomplete', ds.metadata[:status]
  ensure
    teardown_miga
  end

  test 'run_mytaxa_scan! does not reactivate datasets inactive otherwise' do
    ds = miga_dataset
    qd = query_dataset_for(ds)
    ds.inactivate!('Manually disabled')
    ds.recalculate_status
    assert_not qd.inactive_by_errors?

    qd.run_mytaxa_scan!

    assert_not ds.active?
    assert_equal 'Inactive: Manually disabled', ds.metadata[:warn]
    assert_equal 'inactive', ds.metadata[:status]
  ensure
    teardown_miga
  end
end

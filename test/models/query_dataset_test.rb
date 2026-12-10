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
end

require "test_helper"

class ProjectsReferenceDatasetsTest < ActionDispatch::IntegrationTest
  def setup
    # Setup MiGA
    $tmp = Dir.mktmpdir
    ENV["MIGA_HOME"] = $tmp
    FileUtils.touch("#{ENV["MIGA_HOME"]}/.miga_rc")
    FileUtils.cp(
      Rails.root.join("test", "daemon", "daemon.json"),
      "#{ENV["MIGA_HOME"]}/.miga_daemon.json"
    )
    # Setup Web
    Settings.miga_projects = Rails.root.join("tmp").to_s
    @admin = users(:michael)
    @user = users(:archer)
    @project = @admin.projects.create(path: "foo_bar")
    (1 .. 100).each do |i|
      name = "vaz_#{i}"
      MiGA::Dataset.new(@project.miga, name, true, {name:i.to_s})
      @project.miga.add_dataset(name)
    end
  end

  def teardown
    FileUtils.rm_rf $tmp
    ENV["MIGA_HOME"] = nil
    FileUtils.rm_rf @project.miga.path
  end
   
  test "should get show with pagination" do
    log_in_as @user
    get project_reference_datasets_path(@project)
    assert_template "projects/reference_datasets"
    assert_select "ul.pagination"
    assert_select ".dataset-list .card-dataset", count: 10
    assert_select ".card-dataset .dataset-name a[href=?]",
      reference_dataset_path(@project, "vaz_1"), text: "vaz 1"
    assert_select ".dataset-list .card-dataset .timestamp", count: 10
  end

  test "should get last page" do
    log_in_as @user
    get project_reference_datasets_path(@project), params: { page: 4 }
    assert_template "projects/reference_datasets"
    assert_select "ul.pagination"
    assert_select ".dataset-list .card-dataset", count: 10
    assert_select ".card-dataset .dataset-name a[href=?]",
      reference_dataset_path(@project, "vaz_31"), text: "vaz 31"
  end

end

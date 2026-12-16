class QueryDataset < ApplicationRecord
  belongs_to :user
  belongs_to :project
  default_scope -> { order(created_at: :desc) }
  mount_uploader :input_file, InputFileUploader
  mount_uploader :input_file_2, InputFileUploader
  validates :user_id, presence: true
  validates :project_id, presence: true
  validates :name, presence: true, miga_name: true,
    uniqueness: { scope: :user }
  validates :input_file, presence: true, on: :create
  validates :input_type, presence: true,
    inclusion: { in: %w(raw_reads trimmed_fasta assembly) }
  before_create :create_miga_dataset

  def self.by_user_and_project(user, project)
    QueryDataset.where(["user_id=? and project_id=?", user.nil? ? 0 : user.id, project.id])
  end

  def self.complete_new_by_user(user)
    QueryDataset.where(["user_id=? and complete_new=?", user.nil? ? 0 : user.id, true])
  end

  def self.unknown_ready_by_user(user)
    QueryDataset.where(["user_id=? and ready=?", user.nil? ? 0 : user.id, false])
  end

  # Generate a random new accession number
  def self.new_acc
    "M:" + SecureRandom.urlsafe_base64(5).upcase.tap{ |i| i[3]="_" }
  end

  def privileged_user?(test_user)
    return false if test_user.nil?
    return true if test_user == user || test_user.admin?
    false
  end

  def to_param
    self.update(acc: QueryDataset.new_acc) if self.acc.nil?
    self.acc
  end

  # Returns the MiGA name of the dataset
  def miga_name
    name
  end

  # Returns the MiGA dataset object
  def miga
    @miga ||= query_project_miga.dataset(miga_name)
  end

  # Returns the MiGA object for the queries project
  # Note that this is different from +project.miga+, which is the MiGA object
  # of the reference database being queried
  def query_project_miga
    path = user&.query_project_path or return
    unless MiGA::Project.exist?(path)
      require 'miga/cli'

      Rails.logger.info "Creating user project: #{path}"
      cmd = [
        'new', '--project', path, '--type', 'mixed', '--ignore-init',
        '--name', "MiGA_u#{user_id}"
      ]
      err = MiGA::Cli.new(cmd).launch
      raise err if err.is_a? Exception
    end
    @query_project_miga ||= MiGA::Project.load(path)
  end
  
  # Always returns +false+.
  def is_ref? ; false ; end

  alias ref? is_ref?

  # Checks if it's ready
  def ready?
    return true if complete
    return false if miga.nil?

    # Note that we use here +status != :incomplete+ instead of using
    # +status == :complete+ because when +status+ is +:inactive+ it
    # triggers the same ("complete") response
    if miga.status != :incomplete
      update_attribute(:complete, true)
      update_attribute(:complete_new, true)
    end
    complete
  rescue JSON::ParserError
    return false
  end

  # Checks if MyTaxa scan is required for the dataset.
  def run_mytaxa_scan?
    return false if miga.nil?
    return false if miga.is_multi?
    !!(miga.metadata[:run_mytaxa_scan] || !miga.result(:mytaxa_scan).nil?)
  end

  # Tells MiGA to process MyTaxa scan for the dataset. It can be called
  # again on a dataset that was flagged but never processed, to re-queue it.
  # Returns +true+ if the dataset was (re-)queued, +false+ otherwise.
  def run_mytaxa_scan!
    return false if miga.nil? || miga.is_multi?
    return false unless miga.result(:mytaxa_scan).nil?

    miga.metadata[:run_mytaxa_scan] = true
    miga.save
    reactivate_after_errors!
    # The MiGA lair (with --ignore-complete) skips projects with no
    # 'incomplete' dataset, so the status must be recalculated, not unset
    miga.recalculate_status
    miga.project.save! # touch
    update_attribute(:complete, false) if complete
    update_attribute(:complete_new, false) if complete_new
    true
  end

  # Checks if the dataset was inactivated by MiGA after too many failed
  # attempts at a step (as opposed to inactivated for any other reason).
  def inactive_by_errors?
    return false if miga.nil? || miga.active?

    miga.metadata[:warn].to_s.match?(/\AInactive: Too many errors/)
  end

  # Checks if MyTaxa scan was requested but the dataset is not queued for it,
  # i.e., the MiGA lair will never pick it up. See +run_mytaxa_scan!+.
  def mytaxa_scan_stuck?
    return false if miga.nil? || miga.is_multi?
    return false unless miga.metadata[:run_mytaxa_scan]
    return false unless miga.result(:mytaxa_scan).nil?
    return true if inactive_by_errors?

    miga.active? && miga.metadata[:status] != 'incomplete'
  end

  # Checks if Distances is not scheduled yet.
  def run_distances?
    return false if miga.nil?

    !(miga.result(:distances).nil?)
  end

  def run_distances!
    return unless run_distances?

    miga.result(:distances).remove!
    miga.recalculate_status
    miga.project.save! # `touch` to activate daemon
    update_attribute(:complete, false) if complete
    update_attribute(:complete_new, false) if complete_new
  end

  # Sets the "new" flag off
  def complete_seen!
    update_attribute(:complete_new, false) if complete_new
  end

  # Returns the running log of the task (if any)
  def job_log(_task)
    f = File.expand_path("daemon/d/#{miga.name}.log", query_project_miga.path)
    return '' unless File.exist? f
    File.read(f).encode('UTF-8', 'binary',
      invalid: :replace, undef: :replace, replace: '?')
  end

  # Registers parameters in the MiGA object
  def save_in_miga(par)
    raise 'Cannot load MiGA::Dataset object' if miga.nil?
    [:description, :comments, :type].each do |k|
      next if par[k].nil? or par[k].empty?
      miga.metadata[k] = par[k]
    end
    miga.save
    true
  end

  private

  # Reactivates the dataset if (and only if) it was inactivated by errors.
  # MiGA's default +on_activate+ hook also clears the per-step retry
  # counters (_try_<task>), so it is not inactivated again right away
  def reactivate_after_errors!
    miga.activate! if inactive_by_errors?
  end

  def create_miga_dataset
    # Don't do anything if it already exists
    return true if query_project_miga.dataset(miga_name)

    par = {
      name: miga_name,
      query_project_miga: query_project_miga,
      type: 'genome', # <- This will be changed by #save_in_miga
      input_type: input_type.to_s,
      query: true,
      user: user_id
    }
    err = project.create_miga_dataset(
      par,
      input_file.path,
      (input_file_2 && input_file_2.path ? input_file_2.path : nil)
    )
    raise err if err
    query_project_miga.load
  ensure
    # The content is already in the MiGA project (or the import failed), so
    # remove the uploaded files and their (now empty) directories. Note that
    # at this point (+before_create+) the files are still in the CarrierWave
    # cache, so with the files gone CarrierWave skips storing them on commit
    [input_file, input_file_2].each do |i|
      next if i.nil? || i.path.nil?
      File.delete(i.path) if File.exist?(i.path)
      dir = File.dirname(i.path)
      Dir.rmdir(dir) if Dir.exist?(dir) && Dir.empty?(dir)
    rescue SystemCallError => e
      Rails.logger.warn("Could not clean upload #{i.path}: #{e.message}")
    end
  end
end

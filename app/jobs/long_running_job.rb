class LongRunningJob
  include Sidekiq::Job

  def perform
    Rails.logger.info "Job started, sleeping for 60 seconds..."
    sleep 60
    Rails.logger.info "Job completed"
  end
end
# app/jobs/cleanup_old_revisions_job.rb
class CleanupOldRevisionsJob
  include Sidekiq::Job
  sidekiq_options queue: :default, retry: 0

  def perform(dry_run = true)
    result = OldRevisionCleaner.new(dry_run: dry_run).run
    logger.info "[Cleanup] checked=#{result.checked} cleaned=#{result.cleaned} skipped=#{result.skipped}"
  end
end
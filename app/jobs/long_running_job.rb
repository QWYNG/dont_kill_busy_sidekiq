class LongRunningJob
  include Sidekiq::Job
  sidekiq_options queue: :default, retry: 3

  def perform(duration = 60)
    logger.info "🟢 Job started (jid=#{jid}, duration=#{duration}s)"

    duration.times do |i|
      sleep(1)
      if (i + 1) % 10 == 0
        logger.info "⏳ Progress: #{i + 1}/#{duration} (jid=#{jid})"
      end
    end

    logger.info "✅ Job completed (jid=#{jid})"
  end
end
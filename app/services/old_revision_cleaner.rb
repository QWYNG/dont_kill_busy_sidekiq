# app/services/old_revision_cleaner.rb
require 'sidekiq/api'
class OldRevisionCleaner
  Result = Data.define(:checked, :cleaned, :skipped)

  def initialize(dry_run: true)
    @dry_run = dry_run
    @my_revision = ENV['K_REVISION']
    @cloud_run = CloudRunClient.new
  end

  def run
    unless @my_revision
      log "ローカル環境のためスキップ"
      return Result.new(checked: 0, cleaned: 0, skipped: 0)
    end

    revisions = @cloud_run.list_revisions
    my_info = revisions.find { |r| r[:name] == @my_revision }

    unless my_info
      log "⚠️ 自分のリビジョン #{@my_revision} がリスト内に見つかりません"
      return Result.new(checked: 0, cleaned: 0, skipped: 0)
    end

    log "自分: #{@my_revision} (#{my_info[:create_time].iso8601})"

    # 自分より古い全てのリビジョンを対象にする（連続デプロイ対策）
    old_revisions = revisions.select { |r| r[:create_time] < my_info[:create_time] }
    tagged = @cloud_run.tagged_revisions

    checked = 0
    cleaned = 0
    skipped = 0

    old_revisions.each do |rev|
      checked += 1
      tag_info = tagged.find { |t| t[:revision] == rev[:name] }

      unless tag_info
        log "#{rev[:name]}: タグなし（既に管理外）→ スキップ"
        skipped += 1
        next
      end

      process = find_sidekiq_process(rev[:name])

      unless process
        log "#{rev[:name]}: Sidekiq プロセスなし（既に停止済み？）→ タグ削除を試行"
        cleaned += 1 if remove_tag(tag_info[:tag], rev[:name])
        next
      end

      quiet = process['quiet']
      busy = process['busy']
      log "#{rev[:name]}: quiet=#{quiet}, busy=#{busy}"

      if quiet && busy == 0
        cleaned += 1 if remove_tag(tag_info[:tag], rev[:name])
      else
        log "#{rev[:name]}: まだ停止できません（quiet=#{quiet}, busy=#{busy}）"
        skipped += 1
      end
    end

    Result.new(checked: checked, cleaned: cleaned, skipped: skipped)
  end

  private

  def find_sidekiq_process(revision_name)
    Sidekiq::ProcessSet.new.find do |process|
      # 部分一致で照合（tag に追加情報が含まれる場合に対応）
      process['tag']&.include?(revision_name)
    end
  end

  def remove_tag(tag_name, revision_name)
    if @dry_run
      log "🔍 [DRY-RUN] #{revision_name} のタグ '#{tag_name}' を削除する予定"
      true
    else
      log "🗑️ #{revision_name} のタグ '#{tag_name}' を削除します"
      @cloud_run.remove_tag!(tag_name)
    end
  end

  def log(message)
    Rails.logger.info "[OldRevisionCleaner] #{message}"
  end
end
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

    # タグ付きリビジョンだけを取得（軽量な操作）
    tagged = @cloud_run.tagged_revisions

    if tagged.empty?
      log "タグ付きリビジョンなし → スキップ"
      return Result.new(checked: 0, cleaned: 0, skipped: 0)
    end

    # 自分のリビジョン情報だけを個別取得
    my_info = @cloud_run.get_revision(@my_revision)
    unless my_info
      log "⚠️ 自分のリビジョン #{@my_revision} が見つかりません"
      return Result.new(checked: 0, cleaned: 0, skipped: 0)
    end

    log "自分: #{@my_revision} (#{my_info[:create_time].iso8601})"

    checked = 0
    cleaned = 0
    skipped = 0

    # タグ付きリビジョンだけをループ（リビジョン履歴全体は取得しない）
    tagged.each do |tag_info|
      rev_name = tag_info[:revision]

      # 自分自身は除外
      next if rev_name == @my_revision

      checked += 1

      # このリビジョンの情報を個別に取得
      rev_info = @cloud_run.get_revision(rev_name)
      unless rev_info
        log "#{rev_name}: リビジョン情報が取得できません → タグ削除を試行"
        cleaned += 1 if remove_tag(tag_info[:tag], rev_name)
        next
      end

      # 自分より新しいリビジョンにタグが付いている場合はスキップ（連続デプロイ対策）
      if rev_info[:create_time] >= my_info[:create_time]
        log "#{rev_name}: 自分より新しい世代 → スキップ"
        skipped += 1
        next
      end

      process = find_sidekiq_process(rev_name)

      unless process
        log "#{rev_name}: Sidekiq プロセスなし（既に停止済み？）→ タグ削除を試行"
        cleaned += 1 if remove_tag(tag_info[:tag], rev_name)
        next
      end

      quiet = process['quiet']
      busy = process['busy']
      log "#{rev_name}: quiet=#{quiet}, busy=#{busy}"

      if quiet && busy == 0
        cleaned += 1 if remove_tag(tag_info[:tag], rev_name)
      else
        log "#{rev_name}: まだ停止できません（quiet=#{quiet}, busy=#{busy}）"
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
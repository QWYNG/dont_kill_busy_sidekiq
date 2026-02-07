# app/services/cloud_run_client.rb
require 'google/cloud/run/v2'
require 'net/http'

class CloudRunClient
  class Error < StandardError; end

  def initialize(
    project_id: ENV['GOOGLE_CLOUD_PROJECT'],
    service_name: ENV['K_SERVICE'] || 'practice-worker',
    region: ENV['CLOUD_RUN_REGION'] || 'asia-northeast1'
  )
    @service_name = service_name
    @parent = "projects/#{project_id}/locations/#{region}"
    @service_path = "#{@parent}/services/#{service_name}"
    @revisions_client = Google::Cloud::Run::V2::Revisions::Client.new
    @services_client = Google::Cloud::Run::V2::Services::Client.new
  end

  # 全リビジョンを取得（新しい順）
  def list_revisions
    response = @revisions_client.list_revisions(parent: @service_path)
    response.map do |rev|
      {
        name: rev.name.split('/').last,
        create_time: rev.create_time.to_time
      }
    end.sort_by { |r| -r[:create_time].to_i }
  end

  # タグ付きリビジョン名の一覧を取得
  def tagged_revisions
    service = @services_client.get_service(name: @service_path)
    service.traffic.filter_map do |t|
      { revision: t.revision.split('/').last, tag: t.tag } if t.tag.present?
    end
  end

  # タグを削除
  def remove_tag!(tag_name)
    service = @services_client.get_service(name: @service_path)
    new_traffic = service.traffic.reject { |t| t.tag == tag_name }

    @services_client.update_service(
      service: { name: @service_path, traffic: new_traffic },
      update_mask: { paths: ['traffic'] }
    )
    Rails.logger.info "[CloudRunClient] タグ '#{tag_name}' を削除しました"
    true
  rescue => e
    Rails.logger.error "[CloudRunClient] タグ '#{tag_name}' の削除に失敗: #{e.message}"
    false
  end
end
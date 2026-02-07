require 'sidekiq/api'

class SidekiqStatusController < ApplicationController
  def index
    processes = Sidekiq::ProcessSet.new.map do |process|
      {
        identity: process['identity'],
        hostname: process['hostname'],
        pid: process['pid'],
        busy: process['busy'],
        quiet: process['quiet'],
        queues: process['queues'],
        beat: Time.at(process['beat']).iso8601,
      }
    end

    render json: { processes: processes }
  end
end

# 最小限のヘルスチェック用HTTPサーバー
require 'socket'

port = ENV.fetch('PORT', 8080).to_i
server = TCPServer.new('0.0.0.0', port)

puts "Health check server listening on port #{port}"

loop do
  client = server.accept
  request = client.gets

  client.print "HTTP/1.1 200 OK\r\n"
  client.print "Content-Type: text/plain\r\n"
  client.print "\r\n"
  client.print "OK"
  client.close
end
# Dockerfile
FROM ruby:3.4

RUN apt-get update -qq && apt-get install -y \
    build-essential

WORKDIR /app

COPY Gemfile Gemfile.lock ./

RUN bundle install

COPY . .
COPY health_check_server.rb /app/health_check_server.rb

ENV SERVER_TYPE=worker

COPY bin/docker-entrypoint /usr/bin/
RUN chmod +x /usr/bin/docker-entrypoint
ENTRYPOINT ["docker-entrypoint"]
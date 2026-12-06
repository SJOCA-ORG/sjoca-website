# This configuration file will be evaluated by Puma. The top-level methods that
# are invoked here are part of Puma's configuration DSL. For more information
# about methods provided by the DSL, see https://puma.io/puma/Puma/DSL.html.
#
# Puma starts a configurable number of processes (workers) and each process
# serves each request in a thread from an internal thread pool.
#
# You can control the number of workers using ENV["WEB_CONCURRENCY"]. You
# should only set this value when you want to run 2 or more workers. The
# default is already 1. You can set it to `auto` to automatically start a worker
# for each available processor.
#
# The ideal number of threads per worker depends both on how much time the
# application spends waiting for IO operations and on how much you wish to
# prioritize throughput over latency.
#
# As a rule of thumb, increasing the number of threads will increase how much
# traffic a given process can handle (throughput), but due to CRuby's
# Global VM Lock (GVL) it has diminishing returns and will degrade the
# response time (latency) of the application.
#
# The default is set to 3 threads as it's deemed a decent compromise between
# throughput and latency for the average Rails application.
#
# Any libraries that use a connection pool or another resource pool should
# be configured to provide at least as many connections as the number of
# threads. This includes Active Record's `pool` parameter in `database.yml`.
threads_count = ENV.fetch("RAILS_MAX_THREADS", 3)
threads threads_count, threads_count

# Specifies the `port` that Puma will listen on to receive requests; default is 3000.
port ENV.fetch("PORT", 3000)

# Allow puma to be restarted by `bin/rails restart` command.
plugin :tmp_restart

# Specify the PID file. Defaults to tmp/pids/server.pid in development.
# In other environments, only set the PID file if requested.
pidfile ENV["PIDFILE"] if ENV["PIDFILE"]

# Run the job worker inside Puma. The parish's volume is a handful of jobs an
# hour, so a second service would be cost and complexity for nothing.
#
# WEB_CONCURRENCY=1 is refused, because it turns the job queue off WITHOUT
# SAYING SO.
#
# `plugin :solid_queue` runs in the Puma MASTER. Puma preloads the Rails app in
# the master only when there is more than one worker -- puma
# configuration.rb:499, `(@_options[:workers] > 1) && Puma.forkable?`. So at 2
# the master has Rails in it and the plugin works; at 1 it is a bare Puma
# process, the plugin's fork dies with "uninitialized constant SolidQueue", and
# the thread that is supposed to notice the queue has gone dies alongside it on
# `nil.present?` (ActiveSupport is not loaded either). Puma then serves the site
# perfectly, /up stays green, and every editing turn queues up behind nothing at
# all.
#
# That is what happened on 6 December 2026, from a change meant to SAVE memory:
# the queue was absent for ninety minutes and the admin never answered. Nothing
# in the configuration connects the number of web workers to whether jobs run,
# which is why it took a stack trace to find. Hence a guard rather than a
# comment: 0 (single mode, one process, least memory) or 2+ (cluster, preloaded)
# both work, and 1 is the only broken value.
if ENV.fetch("SOLID_QUEUE_IN_PUMA", "true") == "true"
  if ENV.fetch("WEB_CONCURRENCY", "0").to_i == 1
    raise "WEB_CONCURRENCY=1 runs Puma in cluster mode WITHOUT preloading the " \
          "app, so the master has no Rails in it and the Solid Queue plugin " \
          "cannot start -- jobs would silently never run. Use 0 for single " \
          "mode, or 2 or more. See the comment above this check."
  end

  plugin :solid_queue
end

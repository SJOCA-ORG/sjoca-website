# SAY WHETHER JEMALLOC IS ACTUALLY IN USE.
#
# The Dockerfile preloads it to stop the 2GB container being killed mid editing
# turn (see docs/TODO.md, 6 December 2026). The failure mode worth guarding
# against is not a crash: a wrong LD_PRELOAD path is ignored by the loader, so
# the app boots happily on glibc malloc and behaves exactly as it did before.
# Somebody then concludes jemalloc did not help, when it was never loaded.
#
# One line in the log at boot, so the question has an answer that does not
# require a guess. Linux only, hence the file check -- on a Mac this is simply
# not printed.
Rails.application.config.after_initialize do
  maps = "/proc/self/maps"
  next unless File.readable?(maps)

  active = File.foreach(maps).any? { |line| line.include?("jemalloc") }
  Rails.logger.info(
    active ? "memory allocator: jemalloc (preloaded)"
           : "memory allocator: glibc malloc — jemalloc is NOT loaded, check LD_PRELOAD"
  )
rescue StandardError => e
  Rails.logger.debug("could not determine the memory allocator: #{e.class}")
end

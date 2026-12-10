# The browser tests for one of CI's parallel system-test jobs (.github/workflows/ci.yml). Each part runs one browser
# at a time (test/application_system_test_case.rb), so the suite is spread over several machines instead: every file
# in test/system goes to exactly one part, the longest first, each onto the part with the least time so far, using the
# seconds recorded in .github/system-test-timings.json. A file that isn't recorded yet counts as the median.
#
#   ruby script/system_test_shard.rb 2 4               # the files for part 2 of 4, one per line
#   ruby script/system_test_shard.rb --record run.log  # re-record the timings from a verbose run:
#                                                      # bin/rails test test/system -v > run.log
require "json"

module SystemTestShard
  ROOT = File.expand_path("..", __dir__)
  TIMINGS = File.join(ROOT, ".github/system-test-timings.json")

  module_function

  def files
    Dir.chdir(ROOT) { Dir["test/system/**/*_test.rb"].sort }
  end

  def timings
    File.exist?(TIMINGS) ? JSON.parse(File.read(TIMINGS)) : {}
  end

  # [[files for part 1], [files for part 2], ...]
  def parts(total, files: self.files, timings: self.timings)
    known = timings.values_at(*files).compact.sort
    fallback = known.empty? ? 1.0 : known[known.size / 2]
    seconds = files.to_h { |file| [ file, timings.fetch(file, fallback) ] }
    loads = Array.new(total, 0.0)
    parts = Array.new(total) { [] }
    files.sort_by { |file| [ -seconds[file], file ] }.each do |file|
      part = loads.index(loads.min)
      parts[part] << file
      loads[part] += seconds[file]
    end
    parts.map(&:sort)
  end

  # Seconds per file from `bin/rails test test/system -v` ("SignOutTest#test_... = 1.23 s = ."), by each test class's file.
  # The first test of a run has Puma's start-up lines printed between its name and its time.
  def record(log)
    classes = files.each_with_object({}) do |file, map|
      File.read(File.join(ROOT, file)).scan(/^\s*class\s+(\w+)\s*</) { |(name)| map[name] = file }
    end
    totals = Hash.new(0.0)
    waiting = nil
    File.foreach(log) do |line|
      if (match = line.match(/^(\w+)#\S.*? = (?:(\d+(?:\.\d+)?) s = )?/))
        waiting = match[1]
        seconds = match[2]
      elsif waiting && (match = line.match(/^(\d+(?:\.\d+)?) s = /))
        seconds = match[1]
      end
      next unless waiting && seconds
      totals[classes[waiting]] += seconds.to_f if classes.key?(waiting)
      waiting = seconds = nil
    end
    totals.sort.to_h { |file, total| [ file, total.round(1) ] }
  end
end

if $PROGRAM_NAME == __FILE__
  if ARGV.first == "--record"
    log = ARGV[1] or abort "usage: ruby script/system_test_shard.rb --record LOG"
    File.write(SystemTestShard::TIMINGS, JSON.pretty_generate(SystemTestShard.record(log)) + "\n")
  else
    part, total = ARGV.map { |arg| Integer(arg, exception: false) }
    abort "usage: ruby script/system_test_shard.rb PART TOTAL" unless part && total && part.between?(1, total)
    puts SystemTestShard.parts(total)[part - 1]
  end
end

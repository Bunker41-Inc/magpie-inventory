require "test_helper"
require Rails.root.join("script/system_test_shard")

# CI spreads the browser tests over parallel jobs (script/system_test_shard.rb, .github/workflows/ci.yml).
class SystemTestShardTest < ActiveSupport::TestCase
  test "every browser test file runs in exactly one part" do
    files = SystemTestShard.files
    parts = SystemTestShard.parts(4)
    assert_equal 4, parts.size
    assert_equal files.sort, parts.flatten.sort
    assert parts.none?(&:empty?)
  end

  test "the longest go first, each onto the part with the least time so far" do
    timings = { "a" => 10.0, "b" => 6.0, "c" => 5.0, "d" => 4.0, "e" => 1.0 }
    assert_equal [ %w[a], %w[b e], %w[c d] ], SystemTestShard.parts(3, files: timings.keys, timings:)
  end

  test "a file without a recorded time counts as the median" do
    parts = SystemTestShard.parts(2, files: %w[a b c new], timings: { "a" => 9.0, "b" => 3.0, "c" => 1.0 })
    assert_equal [ %w[a], %w[b c new] ], parts
  end

  test "recording adds up each file's tests, including a time printed after Puma's start-up lines" do
    log = Tempfile.new("system-test-log")
    log.write(<<~LOG)
      SignOutTest#test_a_sheet_says_Signing_out = Capybara starting Puma...
      * Listening on http://127.0.0.1:55749
      2.25 s = .
      AccessibilityCrewTest#test_crew_screens_pass_axe_and_reflow_at_320px = 30.5 s = .
      SignOutTest#test_signing_out_clears_the_device = 1.25 s = .
      Finished in 34.0s, 0.1 runs/s.
    LOG
    log.close
    timings = SystemTestShard.record(log.path)
    assert_equal 3.5, timings["test/system/sign_out_test.rb"]
    assert_equal 30.5, timings["test/system/accessibility_crew_test.rb"]
  ensure
    log&.unlink
  end

  test "the recorded timings name only files that exist" do
    stale = SystemTestShard.timings.keys - SystemTestShard.files
    assert_empty stale, "re-record .github/system-test-timings.json (ruby script/system_test_shard.rb --record)"
  end
end

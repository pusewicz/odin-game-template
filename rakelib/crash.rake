# frozen_string_literal: true

CRASH_KINDS = {
  "Assertion" => /panic: This is a test crash/i,
  "Bounds" => /\d+ is out of range 0\.\.<3/,
  "Memory" => /Signal SIG(SEGV|BUS)|Exception 0xC0000005/i,
  "Stack" => /Signal SIG(SEGV|BUS)|Exception 0xC00000FD/i
}.freeze
CRASH_TEST_EXIT_CODE = 86
CRASH_DATA_DIR = "#{BUILD_DIR}/crash_data".freeze
REPORT_FACTS = %w[Commit GPU System Display].freeze

def check_crash_reports(binary, kinds = CRASH_KINDS)
  kinds.each do |kind, message|
    rm_rf CRASH_DATA_DIR, verbose: false
    _, status = yield(binary, "-crash:#{kind}", "-data:#{CRASH_DATA_DIR}", "-mute", "-frames:1")
    abort "#{kind}: the exit code is #{status.exitstatus.inspect}, not #{CRASH_TEST_EXIT_CODE}" unless status.exitstatus == CRASH_TEST_EXIT_CODE

    path = "#{CRASH_DATA_DIR}/crash.txt"
    abort "#{kind}: the game wrote no report" unless File.exist?(path)

    report = File.read(path, encoding: "UTF-8")
    abort "#{kind}: the report has no message:\n#{report}" unless report.match?(message)
    abort "#{kind}: the report has no commit, GPU, system or display" unless REPORT_FACTS.all? { |fact| report.include?("#{fact}: ") }
    abort "#{kind}: the report has no call stack:\n#{report}" unless report.scan(/\+0x\h+/).size >= 3
    abort "#{kind}: the report has a private path:\n#{report}" if report.include?(Dir.home) || report.include?(Dir.pwd)
    yield(binary, "-data:#{CRASH_DATA_DIR}", "-mute", "-frames:1")
    log = FileList["#{CRASH_DATA_DIR}/log*.txt"].map { |file| File.read(file, encoding: "UTF-8") }.join
    abort "#{kind}: the next start does not tell about the report" unless log.include?("The last run crashed")
  end
  puts "The reports of #{kinds.size} crashes are correct"
end

CRASH_BINARIES = {
  "Darwin" => { path: host_binary(:release), base: 0x100000000 },
  "Linux" => { path: "#{BUILD_DIR}/#{LINUX_PLATFORM}/release/#{GAME.fetch(:id)}", base: 0 },
  "Windows" => { path: WINDOWS_SYMBOLS, base: 0x140000000 }
}.freeze

def procedure_table(path)
  output, status = Open3.capture2("nm", path)
  abort "nm cannot read #{path}" unless status.success?
  output.scan(/^(\h+) [Tt] (.*)$/).map { |address, name| [address.hex, name.delete_prefix("_")] }.sort_by(&:first)
end

desc "Show a crash report (REPORT) of a release binary, with the procedures from the binary in #{BUILD_DIR}"
task :crash do
  report = File.read(ENV.fetch("REPORT") { abort "Set REPORT to a crash.txt" }, encoding: "UTF-8")
  binary = CRASH_BINARIES.fetch(report[/^System: (\w+)/, 1]) { abort "The report does not name its system" }
  table = procedure_table(binary.fetch(:path))
  puts(report.gsub(/^(#{Regexp.escape(GAME.fetch(:id))}(?:\.exe)?\+0x(\h+)).*$/) do
    address = binary.fetch(:base) + Regexp.last_match(2).hex
    following = table.bsearch_index { |start, _| start > address } || table.size
    "#{Regexp.last_match(1)} #{table[following - 1].last}"
  end)
end

namespace :smoke do
  desc "Crash in #{CRASH_KINDS.size} ways and check the reports; needs an unlocked display"
  task crash: "build:debug" do
    check_crash_reports(host_binary(:debug)) { |*command| Open3.capture2e(*command) }
  end
end

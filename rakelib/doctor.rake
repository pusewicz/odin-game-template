# frozen_string_literal: true

PLANTED_BUGS = {
  "use_after_free" => { command: ["run", *SANITIZER_FLAGS.fetch(:address)], expected: "heap-use-after-free" },
  "out_of_bounds" => { command: ["run", *SANITIZER_FLAGS.fetch(:address)], expected: "heap-buffer-overflow" },
  "data_race" => { command: ["run", *SANITIZER_FLAGS.fetch(:thread)], expected: "data race" },
  "leak" => { command: ["test", *LEAK_FLAGS], expected: "1 leak" }
}.freeze

desc "Prove that the sanitizers and the leak check find planted bugs on this computer"
task :doctor do
  directory = "#{HOST_BUILD_DIR}/doctor"
  mkdir_p directory, verbose: false
  missed = PLANTED_BUGS.reject do |name, bug|
    mode, *flags = bug.fetch(:command)
    output, status = Open3.capture2e("odin", mode, "doctor/#{name}", "-out:#{directory}/#{name}", *flags, *HOST_FLAGS)
    caught = !status.success? && output.include?(bug.fetch(:expected))
    puts "#{caught ? "found" : "MISSED"}  #{name}"
    puts output unless caught
    caught
  end
  abort "Not found: #{missed.keys.join(", ")}" if missed.any?
end

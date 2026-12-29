# frozen_string_literal: true

TEST_PACKAGES = FileList["src/**/*_test.odin"].pathmap("%d").uniq
FUZZ_TESTS = %w[main.damaged_replays_are_refused_or_safe main.damaged_saves_are_refused_or_safe].freeze
ENGINE_PACKAGES = %r{\Asrc/(engine|host|passes)}

def refusal_pattern(import)
  package = Regexp.escape(import.delete_prefix("core:"))
  return %r{must not import core:#{package}$|/core/#{package}/\w+\.odin\(.*Error} if import.start_with?("core:")

  /Syntax Error:.*\n\s*import forbidden "#{Regexp.escape(import)}"/
end

REFUSED_GLOBALS = ["counter: int", "counter := 1", "counter: int = 1", "first, second: int", "@(private)\ncounter: int",
                   "@private counter: int"].freeze
PERMITTED_GLOBALS = ["LIMIT :: 1", "LIMIT : int : 1", "@(rodata)\nTABLE := [2]int{1, 2}", "run :: proc(count: int) {\n}"].freeze

def test_flags(package)
  engine = package.match?(ENGINE_PACKAGES)
  libraries = engine ? [*engine_flags(HOST_PLATFORM), *link_flags(*engine_link_arguments)] : [*MATH_FLAGS, *link_flags]
  [*libraries, *VET_FLAGS, *HOST_FLAGS, *LEAK_FLAGS]
end

def run_test_packages(name, *flags, packages: TEST_PACKAGES)
  directory = "#{HOST_BUILD_DIR}/#{name}"
  mkdir_p directory, verbose: false
  runs = packages.map do |package|
    binary = "#{directory}/#{package.delete_prefix("src/").tr("/", "_")}"
    command = ["odin", "test", package, "-out:#{binary}", *test_flags(package), *flags]
    [package, "#{binary}.log", Process.spawn(*command, %i[out err] => "#{binary}.log")]
  end
  failed = runs.reject do |package, log, pid|
    passed = Process.wait2(pid).last.success?
    lines = File.readlines(log, encoding: "UTF-8")
    puts "#{package}:", passed ? lines.grep(/Finished/) : lines
    passed
  end
  abort "Tests failed: #{failed.map(&:first).join(", ")}" unless failed.empty?
end

desc "Give damaged saves and replays to their readers, with the address sanitizer (ROUNDS, default 1000000, and SEED)"
task fuzz: :generated do
  run_test_packages "fuzz", *SANITIZER_FLAGS.fetch(:address), "-define:FUZZ_ROUNDS=#{ENV.fetch("ROUNDS", "1000000")}",
                    "-define:FUZZ_SEED=#{ENV.fetch("SEED", "1")}", "-define:ODIN_TEST_NAMES=#{FUZZ_TESTS.join(",")}", packages: ["src/host"]
end

desc "Run all tests"
task test: %w[test:packages test:layers test:imports test:globals test:private]

namespace :test do
  task packages: :generated do
    run_test_packages "test"
  end

  desc "Run the tests with the address sanitizer"
  task asan: :generated do
    run_test_packages "test-address", *SANITIZER_FLAGS.fetch(:address)
  end

  desc "Run the tests with the thread sanitizer"
  task tsan: :generated do
    run_test_packages "test-thread", *SANITIZER_FLAGS.fetch(:thread)
  end

  desc "Prove that the layer check refuses each forbidden import"
  task :layers do
    root = "#{BUILD_DIR}/layer_test"
    FORBIDDEN_IMPORTS.each do |layer, imports|
      imports.each do |path|
        rm_rf root, verbose: false
        mkdir_p root, verbose: false
        cp_r %w[src assets], root, verbose: false
        File.write("#{root}/src/#{layer}/forbidden.odin", "package #{layer}\n\nimport forbidden \"#{path}\"\n\nFORBIDDEN :: forbidden\n")
        errors = layer_errors(layer, "#{root}/src")
        abort "The layer check accepts #{path} in src/#{layer}:\n#{errors}" unless errors.match?(refusal_pattern(path))
      end
    end
    puts "The layer check refuses #{FORBIDDEN_IMPORTS.values.sum(&:size)} forbidden imports"
  end

  desc "Prove that the renderer base and the passes cannot import other parts of the project"
  task :imports do
    refused = [["src/engine/renderer", "../../shared"], ["src/engine/renderer", "../../passes"], ["src/passes", "../game"],
               ["src/passes", "../view"], ["src/passes", "engine:platform"], ["src/passes", "../host"]]
    accepted = refused.select { |folder, path| forbidden_project_imports(folder, "package a\n\nimport \"#{path}\"\n").empty? }
    abort "The check accepts:\n#{accepted.map(&:inspect).join("\n")}" if accepted.any?
    permitted = PROJECT_IMPORTS.fetch("src/passes").map { |path| "import name \"#{path}\"\n" }.join
    abort "The check refuses a permitted import" if forbidden_project_imports("src/passes", permitted).any?
    puts "The check refuses #{refused.size} imports of the renderer base and the passes"
  end

  desc "Prove that the check for changing globals refuses them, and permits constants"
  task :globals do
    root = "#{BUILD_DIR}/globals_test"
    refused = LAYERS.keys.product(REFUSED_GLOBALS + PERMITTED_GLOBALS).select do |layer, source|
      rm_rf root, verbose: false
      mkdir_p "#{root}/#{layer}", verbose: false
      File.write("#{root}/#{layer}/globals.odin", "package #{layer}\n\n#{source}\n")
      mutable_globals(root).any?
    end
    expected = LAYERS.keys.product(REFUSED_GLOBALS)
    wrong = (refused - expected) + (expected - refused)
    abort "The check for globals is wrong for:\n#{wrong.map(&:inspect).join("\n")}" if wrong.any?
    puts "The check refuses #{expected.size} changing globals"
  end
end

# frozen_string_literal: true

TEST_PACKAGES = FileList["src/**/*_test.odin"].pathmap("%d").uniq
ENGINE_PACKAGES = %r{\Asrc/(engine|host|passes)}

def refusal_pattern(import)
  package = Regexp.escape(import.delete_prefix("core:"))
  return %r{must not import core:#{package}$|/core/#{package}/\w+\.odin\(.*Error} if import.start_with?("core:")

  /Syntax Error:.*\n\s*import forbidden "#{Regexp.escape(import)}"/
end

REFUSED_GLOBALS = ["counter: int", "counter := 1", "counter: int = 1", "first, second: int", "@(private)\ncounter: int",
                   "@private counter: int"].freeze
PERMITTED_GLOBALS = ["LIMIT :: 1", "LIMIT : int : 1", "@(rodata)\nTABLE := [2]int{1, 2}", "run :: proc(count: int) {\n}"].freeze

desc "Run all tests"
task test: %w[test:packages test:layers test:imports test:globals test:private]

namespace :test do
  task packages: :generated do
    directory = "#{HOST_BUILD_DIR}/test"
    mkdir_p directory, verbose: false
    runs = TEST_PACKAGES.map do |package|
      name = package.delete_prefix("src/").tr("/", "_")
      log = "#{directory}/#{name}.log"
      flags = package.match?(ENGINE_PACKAGES) ? [*engine_flags(HOST_PLATFORM), *link_flags(*engine_link_arguments)] : [*MATH_FLAGS, *link_flags]
      command = ["odin", "test", package, "-out:#{directory}/#{name}", *flags, *VET_FLAGS, *HOST_FLAGS]
      [package, log, Process.spawn(*command, %i[out err] => log)]
    end
    failed = runs.reject do |package, log, pid|
      passed = Process.wait2(pid).last.success?
      lines = File.readlines(log, encoding: "UTF-8")
      puts "#{package}:", passed ? lines.grep(/Finished/) : lines
      passed
    end
    abort "Tests failed: #{failed.map(&:first).join(", ")}" unless failed.empty?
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

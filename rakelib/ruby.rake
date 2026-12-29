# frozen_string_literal: true

def run_rubocop(*arguments)
  abort "RuboCop is not installed. Run `bundle install`" unless system("bundle", "check", out: File::NULL, err: File::NULL)

  sh "bundle", "exec", "rubocop", *arguments
end

namespace :lint do
  desc "Fail if the Ruby files break the rules of .rubocop.yml; needs `bundle install`"
  task :ruby do
    run_rubocop
  end
end

namespace :fmt do
  desc "Correct the Ruby files with the safe corrections of RuboCop; needs `bundle install`"
  task :ruby do
    run_rubocop "--autocorrect"
  end
end

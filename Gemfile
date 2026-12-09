source 'https://rubygems.org'
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

ruby '~> 3.4.2'

# Core Rails application
gem 'rails', '~> 8.0.0'
gem 'sqlite3', '~> 2.1'
gem 'puma', '~> 6.0'
gem 'bootsnap', '>= 1.4.4', require: false
gem 'octokit' # flaky specs
gem 'rubyzip', require: 'zip' # flaky reporter scripts (artifact zips)

group :test do
  gem 'rspec-ctrf'
  gem 'rspec_junit_formatter'
  gem 'rspec-rails', '~> 6.0'
  gem 'rails-controller-testing'
end

source 'https://rubygems.org'

gem 'execjs', '~> 2.7' 
# Use MiGA base code to communicate with the projects
gem 'miga-base', '~> 1.3'
gem 'rails', '~> 6.1'
gem 'rails-html-sanitizer', '1.6.1'

# Make it safe
gem 'bcrypt', '~> 3.1'
# Styling
gem 'bootstrap', '~> 4.6'
gem 'jquery-rails', '~> 4.4'
gem 'will_paginate', '~> 3.3'
gem 'will_paginate-bootstrap4', '~> 0.2'
gem 'font_awesome5_rails', '~> 1.4'

# Upload files
gem 'carrierwave', '~> 2.2'
# Use sqlite3 as the database for Active Record
gem 'sqlite3', '~> 1.4'
# Use SCSS for stylesheets
gem 'sass-rails', '~> 6.0'
# Use Uglifier as compressor for JavaScript assets
gem 'uglifier', '~> 4.2'
# Use CoffeeScript for .coffee assets and views
gem 'coffee-rails', '~> 5.0'
# The machinery behind code-colors :)
gem 'color', '~> 1.8'
gem 'xxhash', '~> 0.4'
# To spawn NCBI downloads
gem 'spawnling', '~> 2.1'
# To plot stuff
gem 'chartkick', '~> 3.4'
# See https://github.com/rails/execjs#readme for more supported runtimes
# gem 'therubyracer', platforms: :ruby
# To contact RDP via SOAP (the REST client is heavier on RDP's servers)
gem 'savon', '~> 2.12'
# To easily configure local settings
gem 'config', '~> 3.0'

# Turbolinks makes following links in your web application faster.
# Read more: https://github.com/rails/turbolinks
gem 'turbolinks', '~> 5.2'
# Build JSON APIs with ease. Read more: https://github.com/rails/jbuilder
gem 'jbuilder', '~> 2.11'
# bundle exec rake doc:rails generates the API under doc/api.
gem 'sdoc', '~> 2.0', group: :doc

gem 'redcarpet', '~> 3.5'
gem 'dkim', '~> 1.1'

group :development, :test do
  # Call 'byebug' anywhere in the code to stop execution and get a debugger
  # console
  # gem 'byebug'
  gem 'simplecov', '~> 0.21'
  gem 'codeclimate-test-reporter', '~> 1.0'
  # Rails 6.1's test runner is incompatible with minitest 6
  gem 'minitest', '< 6'
  # No longer a default gem in Ruby 3.4, but Rails 6.1's test helpers need it
  gem 'drb'
end

group :test do
  # assert_template and assigns, extracted from Rails 5
  gem 'rails-controller-testing', '~> 1.0'
end

group :development do
  # Access an IRB console on exception pages or by using <%= console %> in views
  gem 'web-console', '~> 4.1'

  # Spring speeds up development by keeping your application running in the
  # background. Read more: https://github.com/rails/spring
  gem 'spring', '~> 2.1'

  # Rails 6.0
  gem 'listen', '~> 3.4'
end

group :production do
  #gem 'pg', '0.17.1'
  gem 'puma', '~> 5.6'
end


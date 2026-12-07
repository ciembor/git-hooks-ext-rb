ENV['MT_NO_PLUGINS'] = '1'
gem 'minitest', '~> 5.0'
Dir[File.join(__dir__, '*_test.rb')].sort.each { |path| require path }

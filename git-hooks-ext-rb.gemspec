require_relative 'lib/git_hooks_ext/version'
Gem::Specification.new do |s|
  s.name = 'git-hooks-ext-rb'
  s.version = GitHooksExt::VERSION
  s.summary = 'Extended Git hook events'
  s.authors = ['git-hooks-ext contributors']
  s.homepage = 'https://github.com/ciembor/git-hooks-ext-rb'
  s.license = 'GPL-2.0-only'
  s.files = Dir['lib/**/*.rb', 'bin/*', 'LICENSE', 'COPYRIGHT', 'README.md', 'ORIGINAL-README.md']
  s.bindir = 'bin'
  s.executables = %w[git-hooks-ext ghe]
  s.required_ruby_version = '>= 2.6'
end

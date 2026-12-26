# Run by GitLab's own `gitlab-rails runner`, with <name>=<scope>,<scope> for each token: prints new ones of the first user.
user = User.find_by_username('root')
ARGV.each do |wanted|
  name, scopes = wanted.split('=')
  # GitLab 16 has no scope of its own for deleting runners.
  scopes = 'api' unless (scopes.split(',').map(&:to_sym) - Gitlab::Auth.all_available_scopes).empty?
  token = user.personal_access_tokens.create!(name: name, scopes: scopes.split(','), expires_at: 2.days.from_now)
  puts "TOKEN #{name} #{token.token}"
end

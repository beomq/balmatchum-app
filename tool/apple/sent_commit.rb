require 'json'
require 'net/http'

# Every upload gets a build number of its own, so App Store Connect cannot tell
# that the same commit comes twice: by the push to main and by hand. The runs of
# the workflow can. They wait for each other (concurrency), so none is missed.
module AppleSentCommit
  WORKFLOW = 'apple-upload.yml'.freeze
  # Its step says so once Apple has taken the build.
  STEP = 'Sent to App Store Connect'.freeze

  # jobs: gives those of all attempts of a run.
  def self.find(runs:, jobs:)
    runs.select { |run| run['head_branch'] == 'main' }.find do |run|
      jobs.call(run).any? do |job|
        (job['steps'] || []).any? { |step| step['name'] == STEP && step['conclusion'] == 'success' }
      end
    end
  end

  def self.get(path)
    uri = URI("#{ENV.fetch('GITHUB_API_URL')}/repos/#{ENV.fetch('GITHUB_REPOSITORY')}/actions/#{path}")
    request = Net::HTTP::Get.new(uri, 'Authorization' => "Bearer #{ENV.fetch('GITHUB_TOKEN')}",
      'Accept' => 'application/vnd.github+json')
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true,
      open_timeout: 20, read_timeout: 60) { |http| http.request(request) }
    raise "GitHub GET failed: HTTP #{response.code}" unless response.code == '200'
    JSON.parse(response.body)
  end

  def self.all(path, key)
    body = get(path)
    raise "More #{key} than one page" if body.fetch('total_count') > body.fetch(key).length
    body.fetch(key)
  end
end

if $PROGRAM_NAME == __FILE__
  sha = ENV.fetch('GITHUB_SHA')
  runs = AppleSentCommit.all("workflows/#{AppleSentCommit::WORKFLOW}/runs?head_sha=#{sha}&per_page=100", 'workflow_runs')
  sent = AppleSentCommit.find(runs: runs,
    jobs: ->(run) { AppleSentCommit.all("runs/#{run.fetch('id')}/jobs?filter=all&per_page=100", 'jobs') })
  if sent
    puts "::error::이 커밋은 이미 App Store Connect에 올렸어요: #{sent.fetch('html_url')}"
    exit 1
  end
  puts "Not sent before: #{sha}"
end
